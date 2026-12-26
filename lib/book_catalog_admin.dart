import 'dart:convert';
import 'package:flutter/material.dart';
import 'admin_dashboard.dart';
import 'circulation.dart';
import 'admin_profile.dart';
import 'adminnotification.dart';
import 'constants/book_categories.dart';
import 'placeholder_screen.dart';
import 'add_book.dart';
import 'services/supabase_service.dart';
import 'widgets/dark_mode_toggle_button.dart';

class BookCatalogScreen extends StatefulWidget {
  final Future<List<Map<String, dynamic>>> Function()? fetchBooks;
  final Future<void> Function(dynamic id)? deleteBook;

  const BookCatalogScreen({
    super.key,
    this.fetchBooks,
    this.deleteBook,
  });

  @override
  State<BookCatalogScreen> createState() => _BookCatalogScreenState();
}

class _BookCatalogScreenState extends State<BookCatalogScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedCategoryChip = 'All Books';
  String? _selectedCategory;
  String? _selectedAuthor;
  String? _selectedPublisher;
  bool _isLoading = true;

  // Initial fallback books to ensure rich UI if database is freshly created or empty
  final List<Map<String, dynamic>> _defaultBooks = [
    {
      'id': 'seed_1',
      'title': 'Introduction to Algorithms (4th Ed.)',
      'author': 'Thomas H. Cormen, Charles E. Leiserson',
      'category': 'Computer Science & Software',
      'shelf_number': 'CS-B2-04',
      'total_copies': 5,
      'circulation': 1,
      'available_copies': 4,
      'created_at': '2024-10-14T10:00:00Z',
    },
    {
      'id': 'seed_2',
      'title': 'Clean Architecture',
      'author': 'Robert C. Martin',
      'category': 'Software Engineering',
      'shelf_number': 'SE-A1-12',
      'total_copies': 3,
      'circulation': 3,
      'available_copies': 0,
      'created_at': '2024-10-12T10:00:00Z',
    },
    {
      'id': 'seed_3',
      'title': 'Principles of Neural Science (5th Ed.)',
      'author': 'Eric R. Kandel, James H. Schwartz',
      'category': 'Neuroscience & Medicine',
      'shelf_number': 'MED-C3-08',
      'total_copies': 4,
      'circulation': 2,
      'available_copies': 2,
      'created_at': '2024-10-10T10:00:00Z',
    },
  ];

  List<Map<String, dynamic>> _allBooks = [];
  List<Map<String, dynamic>> _authors = [];
  List<Map<String, dynamic>> _publishers = [];

  @override
  void initState() {
    super.initState();
    _loadBooks();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadBooks() async {
    final cached = SupabaseService.getCachedBooks();
    if (cached != null && cached.isNotEmpty && _allBooks.isEmpty) {
      _allBooks = List<Map<String, dynamic>>.from(cached);
      _isLoading = false;
    } else if (_allBooks.isEmpty) {
      setState(() {
        _isLoading = true;
      });
    }

    try {
      final fetch = widget.fetchBooks ?? SupabaseService.fetchBooks;
      final results = await Future.wait<dynamic>([
        fetch(),
        SupabaseService.fetchCategories(),
        SupabaseService.fetchAuthors().catchError((_) => <Map<String, dynamic>>[]),
        SupabaseService.fetchPublishers().catchError((_) => <Map<String, dynamic>>[]),
      ]);
      final supabaseBooks = results[0] as List<Map<String, dynamic>>;
      final customCategories = results[1] as List<Map<String, dynamic>>;
      final fetchedAuthors = results[2] as List<Map<String, dynamic>>;
      final fetchedPublishers = results[3] as List<Map<String, dynamic>>;

      for (final cat in customCategories) {
        final name = (cat['name'] ?? '').toString().trim();
        final desc = (cat['description'] ?? '').toString().trim();
        if (name.isNotEmpty) {
          BookCategories.addCategory(name, description: desc);
        }
      }
      for (final b in supabaseBooks) {
        final catName = (b['category'] ?? '').toString().trim();
        if (catName.isNotEmpty) {
          BookCategories.addCategory(catName);
        }
      }

      if (mounted) {
        setState(() {
          if (supabaseBooks.isNotEmpty) {
            _allBooks = List<Map<String, dynamic>>.from(supabaseBooks);
          } else {
            _allBooks = List<Map<String, dynamic>>.from(_defaultBooks);
          }
          _authors = fetchedAuthors;
          _publishers = fetchedPublishers;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Book catalog fetch error: $e');
      if (mounted) {
        setState(() {
          _allBooks = List<Map<String, dynamic>>.from(_defaultBooks);
          _isLoading = false;
        });
      }
    }
  }

  List<Map<String, dynamic>> get _filteredBooks {
    return _allBooks.where((book) {
      final title = (book['title'] ?? '').toString().toLowerCase();
      final author = (book['author'] ?? '').toString().toLowerCase();
      final isbn = (book['isbn'] ?? '').toString().toLowerCase();
      final category = (book['category'] ?? '').toString().toLowerCase();
      final shelf = (book['shelf_number'] ?? '').toString().toLowerCase();

      final matchesSearch = _searchQuery.isEmpty ||
          title.contains(_searchQuery) ||
          author.contains(_searchQuery) ||
          isbn.contains(_searchQuery) ||
          category.contains(_searchQuery) ||
          shelf.contains(_searchQuery);

      if (!matchesSearch) return false;

      if (_selectedCategory != null) {
        return BookCategories.matchesFilter(
          book['category'],
          _selectedCategory,
        );
      }
      if (_selectedAuthor != null) {
        return author.contains(_selectedAuthor!.trim().toLowerCase());
      }
      if (_selectedPublisher != null) {
        final pub = (book['publisher'] ?? '').toString().toLowerCase();
        return pub.contains(_selectedPublisher!.trim().toLowerCase());
      }

      return true;
    }).toList();
  }

  int _countTotalCopies(List<Map<String, dynamic>> books) {
    return books.fold<int>(0, (sum, book) {
      final copies = book['total_copies'];
      if (copies is int) return sum + copies;
      if (copies is String) return sum + (int.tryParse(copies) ?? 0);
      return sum;
    });
  }

  Future<void> _deleteBook(dynamic id, String title) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete Book', style: TextStyle(color: Colors.blue.shade900)),
        content: Text('Are you sure you want to delete "$title" from the catalog?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    if (widget.deleteBook == null &&
        (id == null || id.toString().startsWith('seed_'))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sample preview books cannot be deleted from Supabase.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    try {
      final deleteFn = widget.deleteBook ?? SupabaseService.deleteBook;
      await deleteFn(id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('"$title" deleted successfully.'),
            backgroundColor: Colors.red.shade700,
          ),
        );
        _loadBooks();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to delete "$title": $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final booksToDisplay = _filteredBooks;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? null : Colors.blue.shade50,
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Colors.blue.shade900),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          },
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SMART LIBRARY',
              style: TextStyle(
                color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Text(
              'ENDLESS READING',
              style: TextStyle(color: Colors.grey, fontSize: 10),
            ),
          ],
        ),
        backgroundColor: isDark ? null : Colors.white,
        iconTheme: IconThemeData(color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.grey),
            tooltip: 'Refresh Books',
            onPressed: _loadBooks,
          ),
          const DarkModeToggleButton(),
          IconButton(
            icon: const Icon(Icons.notifications_outlined, color: Colors.red),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AdminNotificationScreen()),
              );
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadBooks,
        color: Colors.blue.shade700,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Section
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Book Catalog',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
                    ),
                  ),
                  Text(
                    'Inventory & Circulation Management',
                    style: TextStyle(
                      color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Search Bar
              TextField(
                controller: _searchController,
                onChanged: (val) {
                  setState(() {
                    _searchQuery = val.trim().toLowerCase();
                  });
                },
                decoration: InputDecoration(
                  hintText: 'Search books by title, ISBN, author...',
                  hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
                  prefixIcon: Icon(Icons.search, color: Colors.blue.shade700),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {
                              _searchQuery = '';
                            });
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: isDark ? null : Colors.white,
                  contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Category Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildChip(
                      'All Books',
                      _selectedCategoryChip == 'All Books' &&
                          _selectedCategory == null &&
                          _selectedAuthor == null &&
                          _selectedPublisher == null,
                      onTap: () {
                        setState(() {
                          _selectedCategoryChip = 'All Books';
                          _selectedCategory = null;
                          _selectedAuthor = null;
                          _selectedPublisher = null;
                        });
                      },
                    ),
                    _buildChip(
                      _selectedCategory != null
                          ? 'Categories: $_selectedCategory'
                          : 'Categories',
                      _selectedCategoryChip == 'Categories' ||
                          _selectedCategory != null,
                      icon: Icons.category_outlined,
                      showDropdownIcon: true,
                      onTap: _showFilterBottomSheet,
                    ),
                    _buildChip(
                      _selectedAuthor != null
                          ? 'Author: $_selectedAuthor'
                          : 'Authors',
                      _selectedCategoryChip == 'Authors' ||
                          _selectedAuthor != null,
                      icon: Icons.person_outline,
                      showDropdownIcon: true,
                      onTap: _showAuthorsBottomSheet,
                    ),
                    _buildChip(
                      _selectedPublisher != null
                          ? 'Publisher: $_selectedPublisher'
                          : 'Publishers',
                      _selectedCategoryChip == 'Publishers' ||
                          _selectedPublisher != null,
                      icon: Icons.business_outlined,
                      showDropdownIcon: true,
                      onTap: _showPublishersBottomSheet,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Summary Row
              Row(
                children: [
                  Icon(Icons.circle, size: 10, color: Colors.blue.shade700),
                  const SizedBox(width: 4),
                  Text(
                    '${booksToDisplay.length}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const Text(' Titles  •  '),
                  Text(
                    '${_countTotalCopies(booksToDisplay)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const Text(' Copies'),
                  const Spacer(),
                  Text(
                    'Sort: Recently Added',
                    style: TextStyle(
                      color: Colors.blue.shade700,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                  Icon(Icons.keyboard_arrow_down, color: Colors.blue.shade700, size: 18),
                ],
              ),
              const SizedBox(height: 16),

              // Loading State or Empty State or Books List
              if (_isLoading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32.0),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (booksToDisplay.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: isDark ? Theme.of(context).cardColor : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.menu_book, size: 48, color: Colors.grey.shade400),
                      const SizedBox(height: 12),
                      Text(
                        'No books found',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _selectedCategory != null && _searchQuery.isNotEmpty
                            ? 'No "$_selectedCategory" books matching "$_searchQuery"'
                            : _selectedCategory != null
                                ? 'No books found in category "$_selectedCategory".'
                                : _searchQuery.isNotEmpty
                                    ? 'No results matching "$_searchQuery"'
                                    : 'Click "Add Book" below to add your first book!',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                      ),
                      if (_selectedCategory != null) ...[
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () {
                            setState(() {
                              _selectedCategory = null;
                              _selectedCategoryChip = 'All Books';
                            });
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.blue.shade700,
                            side: BorderSide(color: Colors.blue.shade200),
                          ),
                          child: const Text('Show All Books'),
                        ),
                      ],
                    ],
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: booksToDisplay.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 16),
                  itemBuilder: (context, index) {
                    final book = booksToDisplay[index];
                    return _buildDynamicBookCard(context, book);
                  },
                ),
              const SizedBox(height: 80),
            ],
          ),
        ),
      ),

      // Fixed Floating Action Button (no static method tear-off)
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final added = await Navigator.push<bool>(
            context,
            MaterialPageRoute(
              builder: (context) =>
                  AddBookScreen(onSave: SupabaseService.insertBook),
            ),
          );
          if (added == true) {
            _loadBooks();
          }
        },
        backgroundColor: Colors.blue.shade700,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Add Book', style: TextStyle(color: Colors.white)),
      ),

      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: 1,
        selectedItemColor: Colors.blue.shade700,
        unselectedItemColor: Colors.grey,
        onTap: (index) {
          if (index == 0) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const AdminDashboard()),
            );
          } else if (index == 2) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const CirculationScreen()),
            );
          } else if (index == 3) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const AdminNotificationScreen()),
            );
          } else if (index == 4) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const AdminProfileScreen()),
            );
          }
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_outlined), label: 'Dashboard'),
          BottomNavigationBarItem(icon: Icon(Icons.menu_book), label: 'Catalog'),
          BottomNavigationBarItem(icon: Icon(Icons.swap_horiz), label: 'Circulation'),
          BottomNavigationBarItem(icon: Icon(Icons.notifications_none), label: 'Alerts'),
          BottomNavigationBarItem(icon: Icon(Icons.person_outline), label: 'Profile'),
        ],
      ),
    );
  }

  void _showAuthorsBottomSheet() {
    _showEntityBottomSheet(
      title: 'Select Author',
      selectedValue: _selectedAuthor,
      items: _authors,
      icon: Icons.person_outline,
      emptyLabel: 'No authors added yet.',
      addButtonLabel: 'Add New Author',
      subtitleBuilder: (item) {
        final name = (item['name'] ?? '').toString().trim();
        final bio = (item['bio'] ?? '').toString().trim();
        final count = _allBooks
            .where((b) => (b['author'] ?? '').toString().toLowerCase().contains(name.toLowerCase()))
            .length;
        return [
          if (bio.isNotEmpty) bio,
          '$count book${count == 1 ? '' : 's'} in catalog',
        ].join(' • ');
      },
      onReset: () {
        setState(() {
          _selectedAuthor = null;
          _selectedCategoryChip = 'All Books';
        });
      },
      onSelect: (name) {
        setState(() {
          _selectedAuthor = name;
          _selectedCategory = null;
          _selectedPublisher = null;
          _selectedCategoryChip = 'Authors';
        });
      },
      onAddNew: (sheetSetState) => _showAddAuthorDialog(sheetSetState),
      onEdit: (sheetSetState, item) => _showEditAuthorDialog(sheetSetState, item),
      onDelete: (sheetSetState, item) => _deleteAuthor(sheetSetState, item),
    );
  }

  void _showPublishersBottomSheet() {
    _showEntityBottomSheet(
      title: 'Select Publisher',
      selectedValue: _selectedPublisher,
      items: _publishers,
      icon: Icons.business_outlined,
      emptyLabel: 'No publishers added yet.',
      addButtonLabel: 'Add New Publisher',
      subtitleBuilder: (item) {
        final name = (item['name'] ?? '').toString().trim();
        final address = (item['address'] ?? '').toString().trim();
        final contact = (item['contact'] ?? '').toString().trim();
        final count = _allBooks
            .where((b) => (b['publisher'] ?? '').toString().toLowerCase().contains(name.toLowerCase()))
            .length;
        return [
          if (address.isNotEmpty) address,
          if (contact.isNotEmpty) contact,
          '$count book${count == 1 ? '' : 's'} in catalog',
        ].join(' • ');
      },
      onReset: () {
        setState(() {
          _selectedPublisher = null;
          _selectedCategoryChip = 'All Books';
        });
      },
      onSelect: (name) {
        setState(() {
          _selectedPublisher = name;
          _selectedCategory = null;
          _selectedAuthor = null;
          _selectedCategoryChip = 'Publishers';
        });
      },
      onAddNew: (sheetSetState) => _showAddPublisherDialog(sheetSetState),
      onEdit: (sheetSetState, item) => _showEditPublisherDialog(sheetSetState, item),
      onDelete: (sheetSetState, item) => _deletePublisher(sheetSetState, item),
    );
  }

  void _showEntityBottomSheet({
    required String title,
    required String? selectedValue,
    required List<Map<String, dynamic>> items,
    required IconData icon,
    required String emptyLabel,
    required String addButtonLabel,
    required String Function(Map<String, dynamic>) subtitleBuilder,
    required VoidCallback onReset,
    required ValueChanged<String> onSelect,
    required Future<void> Function(StateSetter) onAddNew,
    required Future<void> Function(StateSetter, Map<String, dynamic>) onEdit,
    required Future<void> Function(StateSetter, Map<String, dynamic>) onDelete,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? Theme.of(context).cardColor : Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, sheetSetState) {
          final currentItems = title == 'Select Author' ? _authors : _publishers;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue.shade900,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (selectedValue != null)
                            TextButton(
                              onPressed: () {
                                onReset();
                                Navigator.pop(ctx);
                              },
                              child: Text(
                                'All Books',
                                style: TextStyle(
                                  color: Colors.blue.shade700,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Divider(),
                  const SizedBox(height: 6),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (currentItems.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Text(
                                emptyLabel,
                                style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                              ),
                            )
                          else
                            ...currentItems.map((item) {
                              final name = (item['name'] ?? '').toString().trim();
                              final subtitle = subtitleBuilder(item);
                              final isSelected = selectedValue != null &&
                                  selectedValue.trim().toLowerCase() == name.toLowerCase();

                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () {
                                    onSelect(name);
                                    Navigator.pop(ctx);
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? Colors.blue.shade50
                                          : const Color(0xFFF8FAFC),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: isSelected
                                            ? Colors.blue.shade700
                                            : Colors.grey.shade200,
                                        width: isSelected ? 1.5 : 1,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(10),
                                          decoration: BoxDecoration(
                                            color: isSelected
                                                ? Colors.blue.shade700
                                                : Colors.blue.shade50,
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Icon(
                                            icon,
                                            size: 20,
                                            color: isSelected
                                                ? Colors.white
                                                : Colors.blue.shade700,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                name,
                                                style: TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.blue.shade900,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                subtitle,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: Colors.grey.shade600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (isSelected) ...[
                                          const SizedBox(width: 4),
                                          Icon(
                                            Icons.check_circle,
                                            color: Colors.blue.shade700,
                                            size: 18,
                                          ),
                                        ],
                                        IconButton(
                                          icon: Icon(
                                            Icons.edit_outlined,
                                            size: 18,
                                            color: Colors.blue.shade700,
                                          ),
                                          tooltip: 'Edit',
                                          visualDensity: VisualDensity.compact,
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                          onPressed: () => onEdit(sheetSetState, item),
                                        ),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            size: 18,
                                            color: Colors.redAccent,
                                          ),
                                          tooltip: 'Delete',
                                          visualDensity: VisualDensity.compact,
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                          onPressed: () => onDelete(sheetSetState, item),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }),
                          const SizedBox(height: 4),
                          InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => onAddNew(sheetSetState),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade50,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: Colors.blue.shade300,
                                  width: 1.2,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.add_circle_outline,
                                    color: Colors.blue.shade700,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    addButtonLabel,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.blue.shade800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showAddAuthorDialog(StateSetter sheetSetState) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => const _AddAuthorDialog(),
    );
    if (saved == true && mounted) {
      await _loadBooks();
      sheetSetState(() {});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Author added to Supabase!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  Future<void> _showEditAuthorDialog(
    StateSetter sheetSetState,
    Map<String, dynamic> author,
  ) async {
    final oldName = (author['name'] ?? '').toString().trim();
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _AddAuthorDialog(existingAuthor: author),
    );
    if (saved == true && mounted) {
      await _loadBooks();
      sheetSetState(() {});
      if (_selectedAuthor != null &&
          _selectedAuthor!.toLowerCase() == oldName.toLowerCase()) {
        setState(() => _selectedAuthor = null);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Author updated!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  Future<void> _deleteAuthor(
    StateSetter sheetSetState,
    Map<String, dynamic> author,
  ) async {
    final name = (author['name'] ?? 'Author').toString().trim();
    final id = author['id'];
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Author'),
        content: Text('Are you sure you want to delete "$name"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm != true || id == null) return;

    try {
      await SupabaseService.deleteAuthor(id);
      if (!mounted) return;
      await _loadBooks();
      if (_selectedAuthor != null &&
          _selectedAuthor!.toLowerCase() == name.toLowerCase()) {
        setState(() {
          _selectedAuthor = null;
          _selectedCategoryChip = 'All Books';
        });
      }
      sheetSetState(() {});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Author "$name" deleted.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to delete author: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  Future<void> _showAddPublisherDialog(StateSetter sheetSetState) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => const _AddPublisherDialog(),
    );
    if (saved == true && mounted) {
      await _loadBooks();
      sheetSetState(() {});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Publisher added to Supabase!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  Future<void> _showEditPublisherDialog(
    StateSetter sheetSetState,
    Map<String, dynamic> publisher,
  ) async {
    final oldName = (publisher['name'] ?? '').toString().trim();
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _AddPublisherDialog(existingPublisher: publisher),
    );
    if (saved == true && mounted) {
      await _loadBooks();
      sheetSetState(() {});
      if (_selectedPublisher != null &&
          _selectedPublisher!.toLowerCase() == oldName.toLowerCase()) {
        setState(() => _selectedPublisher = null);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Publisher updated!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  Future<void> _deletePublisher(
    StateSetter sheetSetState,
    Map<String, dynamic> publisher,
  ) async {
    final name = (publisher['name'] ?? 'Publisher').toString().trim();
    final id = publisher['id'];
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Publisher'),
        content: Text('Are you sure you want to delete "$name"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm != true || id == null) return;

    try {
      await SupabaseService.deletePublisher(id);
      if (!mounted) return;
      await _loadBooks();
      if (_selectedPublisher != null &&
          _selectedPublisher!.toLowerCase() == name.toLowerCase()) {
        setState(() {
          _selectedPublisher = null;
          _selectedCategoryChip = 'All Books';
        });
      }
      sheetSetState(() {});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Publisher "$name" deleted.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to delete publisher: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  Widget _buildChip(
    String label,
    bool isSelected, {
    IconData? icon,
    bool showDropdownIcon = false,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap ??
          () {
            setState(() {
              _selectedCategoryChip = label;
              _selectedCategory = null;
            });
          },
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.blue.shade700 : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: isSelected ? null : Border.all(color: Colors.grey.shade300),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 16,
                color: isSelected ? Colors.white : Colors.blue.shade700,
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : Colors.grey.shade700,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (showDropdownIcon) ...[
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down,
                size: 16,
                color: isSelected ? Colors.white : Colors.grey.shade700,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDynamicBookCard(BuildContext context, Map<String, dynamic> book) {
    final title = book['title'] ?? 'Untitled Book';
    final author = book['author'] ?? 'Unknown Author';
    final category = book['category'] ?? 'General';
    final shelf = (book['shelf_number'] ?? 'N/A').toString();

    final totalCopies = (book['total_copies'] ?? 1).toString();
    final circulation = (book['circulation'] ?? 0).toString();
    final availableCopies = (book['available_copies'] ?? totalCopies).toString();

    final availInt = int.tryParse(availableCopies) ?? 0;
    final isAvailable = availInt > 0;
    final statusText = isAvailable ? 'Available • $availableCopies Copies' : 'Out of Stock • 0 Available';
    final statusColor = isAvailable ? Colors.green : Colors.orange;

    final coverImageUrl = book['cover_image_url'] as String?;
    final createdAt = book['created_at'] != null
        ? _formatDate(book['created_at'].toString())
        : 'Oct 14, 2024';

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? Theme.of(context).cardColor : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.blue.shade900.withAlpha(10),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildCoverThumbnail(coverImageUrl),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: Colors.blue.shade900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(author, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusColor.withAlpha(25),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        statusText,
                        style: TextStyle(
                          color: statusColor,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Category: $category',
                      style: TextStyle(color: Colors.blue.shade900, fontSize: 12),
                    ),
                  ],
                ),
              )
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildStatColumn('SHELF', shelf, Colors.blue.shade900),
                _buildStatColumn('TOTAL', totalCopies, Colors.blue.shade900),
                _buildStatColumn('CIRCULATION', circulation, Colors.cyan),
                _buildStatColumn('IN LIBRARY', availableCopies, Colors.green),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Added: $createdAt',
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      final updated = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(
                          builder: (context) => AddBookScreen(initialBook: book),
                        ),
                      );
                      if (updated == true) {
                        _loadBooks();
                      }
                    },
                    icon: const Icon(Icons.edit, size: 14),
                    label: const Text('Edit', style: TextStyle(fontSize: 12)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.blue.shade700,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => _deleteBook(book['id'], title),
                    icon: const Icon(Icons.delete, size: 14),
                    label: const Text('Delete', style: TextStyle(fontSize: 12)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      side: BorderSide(color: Colors.red.shade100),
                    ),
                  ),
                ],
              )
            ],
          )
        ],
      ),
    );
  }

  Widget _buildCoverThumbnail(String? coverImageUrl) {
    if (coverImageUrl != null && coverImageUrl.isNotEmpty) {
      if (coverImageUrl.startsWith('http://') || coverImageUrl.startsWith('https://')) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.network(
            coverImageUrl,
            width: 60,
            height: 80,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _buildPlaceholderCover(),
          ),
        );
      } else if (coverImageUrl.startsWith('data:image')) {
        try {
          final commaIndex = coverImageUrl.indexOf(',');
          final base64Data = commaIndex != -1 ? coverImageUrl.substring(commaIndex + 1) : coverImageUrl;
          final bytes = base64Decode(base64Data);
          return ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.memory(
              bytes,
              width: 60,
              height: 80,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _buildPlaceholderCover(),
            ),
          );
        } catch (_) {
          return _buildPlaceholderCover();
        }
      }
    }
    return _buildPlaceholderCover();
  }

  Widget _buildPlaceholderCover() {
    return Container(
      width: 60,
      height: 80,
      decoration: BoxDecoration(
        color: Colors.blue.shade100.withAlpha(100),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(Icons.menu_book, color: Colors.blue.shade700, size: 28),
    );
  }

  Widget _buildStatColumn(String label, String value, Color valueColor) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Colors.grey,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  String _formatDate(String isoString) {
    try {
      final date = DateTime.parse(isoString);
      const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      return '${months[date.month - 1]} ${date.day}, ${date.year}';
    } catch (_) {
      return 'Recently';
    }
  }

  Future<void> _showAddCategoryDialog(StateSetter sheetSetState) async {
    final added = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => const _AddCategoryDialog(),
    );
    if (added == null || !mounted) return;

    final name = added['name'] ?? '';
    final desc = added['description'] ?? '';
    final inserted = BookCategories.addCategory(name, description: desc);
    if (!inserted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Category "$name" already exists.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    await SupabaseService.insertCategory(name: name, description: desc);
    if (!mounted) return;
    sheetSetState(() {});
    setState(() {
      _selectedCategory = name;
      _selectedCategoryChip = 'Categories';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Category "$name" added!'),
        backgroundColor: Colors.green,
      ),
    );
  }

  Future<void> _showEditCategoryDialog(
    StateSetter sheetSetState,
    BookCategoryInfo cat,
  ) async {
    final edited = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _AddCategoryDialog(
        initialName: cat.name,
        initialDescription: cat.description,
      ),
    );
    if (edited == null || !mounted) return;

    final newName = edited['name'] ?? '';
    final newDesc = edited['description'] ?? '';
    final ok = BookCategories.updateCategory(
      cat.name,
      newName: newName,
      description: newDesc,
    );
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not update category to "$newName".'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    await SupabaseService.updateCategory(
      oldName: cat.name,
      newName: newName,
      description: newDesc,
    );
    if (!mounted) return;
    if (_selectedCategory != null &&
        _selectedCategory!.toLowerCase() == cat.name.toLowerCase()) {
      setState(() => _selectedCategory = newName);
    }
    sheetSetState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Category "$newName" updated!'),
        backgroundColor: Colors.green,
      ),
    );
  }

  Future<void> _deleteCategory(
    StateSetter sheetSetState,
    BookCategoryInfo cat,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Category'),
        content: Text('Are you sure you want to delete "${cat.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    BookCategories.removeCategory(cat.name);
    await SupabaseService.deleteCategory(cat.name);
    if (!mounted) return;
    if (_selectedCategory != null &&
        _selectedCategory!.toLowerCase() == cat.name.toLowerCase()) {
      setState(() {
        _selectedCategory = null;
        _selectedCategoryChip = 'All Books';
      });
    }
    sheetSetState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Category "${cat.name}" deleted.'),
        backgroundColor: Colors.green,
      ),
    );
  }

  void _showFilterBottomSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? Theme.of(context).cardColor : Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, sheetSetState) => SafeArea(
          child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Select Book Category',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.blue.shade900,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_selectedCategory != null)
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _selectedCategory = null;
                              _selectedCategoryChip = 'All Books';
                            });
                            Navigator.pop(ctx);
                          },
                          child: Text(
                            'All Books',
                            style: TextStyle(
                              color: Colors.blue.shade700,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Divider(),
              const SizedBox(height: 6),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ...BookCategories.items.map((cat) {
                        final isSelected = BookCategories.matchesFilter(
                          cat.name,
                          _selectedCategory,
                        );
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              setState(() {
                                _selectedCategory = cat.name;
                                _selectedCategoryChip = 'Categories';
                              });
                              Navigator.pop(ctx);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? Colors.blue.shade50
                                    : const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isSelected
                                      ? Colors.blue.shade700
                                      : Colors.grey.shade200,
                                  width: isSelected ? 1.5 : 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? Colors.blue.shade700
                                          : Colors.blue.shade50,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      cat.icon,
                                      size: 20,
                                      color: isSelected
                                          ? Colors.white
                                          : Colors.blue.shade700,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          cat.name,
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.blue.shade900,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          cat.description,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: Colors.grey.shade600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isSelected) ...[
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.check_circle,
                                      color: Colors.blue.shade700,
                                      size: 18,
                                    ),
                                  ],
                                  IconButton(
                                    icon: Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                      color: Colors.blue.shade700,
                                    ),
                                    tooltip: 'Edit',
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                    onPressed: () => _showEditCategoryDialog(sheetSetState, cat),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                      color: Colors.redAccent,
                                    ),
                                    tooltip: 'Delete',
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                    onPressed: () => _deleteCategory(sheetSetState, cat),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                      const SizedBox(height: 4),
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _showAddCategoryDialog(sheetSetState),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.blue.shade300,
                              width: 1.2,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.add_circle_outline,
                                color: Colors.blue.shade700,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Add New Category',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blue.shade800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

class _AddCategoryDialog extends StatefulWidget {
  final String? initialName;
  final String? initialDescription;

  const _AddCategoryDialog({
    this.initialName,
    this.initialDescription,
  });

  @override
  State<_AddCategoryDialog> createState() => _AddCategoryDialogState();
}

class _AddCategoryDialogState extends State<_AddCategoryDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _descController;

  bool get _isEditing => widget.initialName != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName ?? '');
    _descController = TextEditingController(text: widget.initialDescription ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Edit Book Category' : 'Add Book Category'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameController,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Category Name',
              hintText: 'e.g. Biography',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _descController,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Description (Optional)',
              hintText: 'Short description of books in this category',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.blue.shade700),
          onPressed: () {
            final name = _nameController.text.trim();
            if (name.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Please enter a category name.'),
                  backgroundColor: Colors.redAccent,
                ),
              );
              return;
            }
            Navigator.pop(context, {
              'name': name,
              'description': _descController.text.trim(),
            });
          },
          child: Text(
            _isEditing ? 'Save Changes' : 'Add Category',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ],
    );
  }
}

class _AddAuthorDialog extends StatefulWidget {
  final Map<String, dynamic>? existingAuthor;

  const _AddAuthorDialog({this.existingAuthor});

  @override
  State<_AddAuthorDialog> createState() => _AddAuthorDialogState();
}

class _AddAuthorDialogState extends State<_AddAuthorDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _bioController;
  bool _isSaving = false;

  bool get _isEditing => widget.existingAuthor != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: (widget.existingAuthor?['name'] ?? '').toString(),
    );
    _bioController = TextEditingController(
      text: (widget.existingAuthor?['bio'] ?? '').toString(),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter author name.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }
    setState(() => _isSaving = true);
    try {
      if (_isEditing) {
        await SupabaseService.updateAuthor(
          id: widget.existingAuthor!['id'],
          name: name,
          bio: _bioController.text.trim(),
        );
      } else {
        await SupabaseService.insertAuthor(
          name: name,
          bio: _bioController.text.trim(),
        );
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to save author: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Edit Author' : 'Add Author'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameController,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Author Name',
              hintText: 'e.g. Humayun Ahmed',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _bioController,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Bio / Specialty (Optional)',
              hintText: 'e.g. Bengali novelist & dramatist',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.blue.shade700),
          onPressed: _isSaving ? null : _save,
          child: Text(
            _isSaving ? 'Saving...' : (_isEditing ? 'Save Changes' : 'Save Author'),
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ],
    );
  }
}

class _AddPublisherDialog extends StatefulWidget {
  final Map<String, dynamic>? existingPublisher;

  const _AddPublisherDialog({this.existingPublisher});

  @override
  State<_AddPublisherDialog> createState() => _AddPublisherDialogState();
}

class _AddPublisherDialogState extends State<_AddPublisherDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _addressController;
  late final TextEditingController _contactController;
  bool _isSaving = false;

  bool get _isEditing => widget.existingPublisher != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: (widget.existingPublisher?['name'] ?? '').toString(),
    );
    _addressController = TextEditingController(
      text: (widget.existingPublisher?['address'] ?? '').toString(),
    );
    _contactController = TextEditingController(
      text: (widget.existingPublisher?['contact'] ?? '').toString(),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _contactController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter publisher name.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }
    setState(() => _isSaving = true);
    try {
      if (_isEditing) {
        await SupabaseService.updatePublisher(
          id: widget.existingPublisher!['id'],
          name: name,
          address: _addressController.text.trim(),
          contact: _contactController.text.trim(),
        );
      } else {
        await SupabaseService.insertPublisher(
          name: name,
          address: _addressController.text.trim(),
          contact: _contactController.text.trim(),
        );
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to save publisher: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Edit Publisher' : 'Add Publisher'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameController,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Publisher Name',
              hintText: 'e.g. MIT Press',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _addressController,
            decoration: const InputDecoration(
              labelText: 'Address (Optional)',
              hintText: 'e.g. Dhaka, Bangladesh',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _contactController,
            decoration: const InputDecoration(
              labelText: 'Contact / Email (Optional)',
              hintText: 'e.g. info@publisher.com',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.blue.shade700),
          onPressed: _isSaving ? null : _save,
          child: Text(
            _isSaving ? 'Saving...' : (_isEditing ? 'Save Changes' : 'Save Publisher'),
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ],
    );
  }
}