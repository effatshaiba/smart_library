import 'dart:convert';
import 'package:flutter/material.dart';
import 'member_dashboard.dart';
import 'member_borrowing_history.dart';
import 'member_profile.dart';
import 'membernotification.dart';
import 'book_reservation_member.dart';
import 'constants/book_categories.dart';
import 'placeholder_screen.dart';
import 'services/supabase_service.dart';
import 'widgets/dark_mode_toggle_button.dart';

class MemberCatalogScreen extends StatefulWidget {
  const MemberCatalogScreen({super.key});

  @override
  State<MemberCatalogScreen> createState() => _MemberCatalogScreenState();
}

class _MemberCatalogScreenState extends State<MemberCatalogScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedCategoryChip = 'All •';
  String? _selectedCategory;
  bool _isLoading = true;

  // Fallback seed books to ensure rich UI when offline or if database is empty
  final List<Map<String, dynamic>> _defaultBooks = [
    {
      'id': 'seed_1',
      'title': 'Introduction to Algorithms (4th Ed.)',
      'author': 'Thomas H. Cormen, Charles E. Leiserson',
      'category': 'Computer Science',
      'shelf_number': 'CS-B2-04',
      'isbn': '978-0262046305',
      'publisher': 'MIT Press',
      'publication_year': '2022',
      'total_copies': 5,
      'circulation': 1,
      'available_copies': 4,
      'description': 'A comprehensive textbook covering a broad range of contemporary algorithms in depth.',
    },
    {
      'id': 'seed_2',
      'title': 'Clean Architecture',
      'author': 'Robert C. Martin',
      'category': 'Software Engineering',
      'shelf_number': 'SE-A1-12',
      'isbn': '978-0134494166',
      'publisher': 'Prentice Hall',
      'publication_year': '2017',
      'total_copies': 3,
      'circulation': 3,
      'available_copies': 0,
      'description': 'A craftsman\'s guide to software structure, design patterns, and clean maintainable code.',
    },
    {
      'id': 'seed_3',
      'title': 'Designing Data-Intensive Applications',
      'author': 'Martin Kleppmann',
      'category': 'Data Systems',
      'shelf_number': 'CS-D3-19',
      'isbn': '978-1449373320',
      'publisher': 'O\'Reilly Media',
      'publication_year': '2017',
      'total_copies': 3,
      'circulation': 2,
      'available_copies': 1,
      'description': 'The definitive guide to the architecture of storage engines, distributed consensus, and stream processing.',
    },
    {
      'id': 'seed_4',
      'title': 'Principles of Neural Science (5th Ed.)',
      'author': 'Eric R. Kandel, James H. Schwartz',
      'category': 'Neuroscience & Medicine',
      'shelf_number': 'MED-N1-08',
      'isbn': '978-0071390118',
      'publisher': 'McGraw-Hill',
      'publication_year': '2012',
      'total_copies': 4,
      'circulation': 2,
      'available_copies': 2,
      'description': 'Deciphering the link between the human brain, mind, and molecular neuroscience.',
    },
  ];

  List<Map<String, dynamic>> _allBooks = [];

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
      final results = await Future.wait([
        SupabaseService.fetchBooks(),
        SupabaseService.fetchBookBorrowCounts(),
      ]);
      final supabaseBooks = results[0] as List<Map<String, dynamic>>;
      final borrowCounts =
          results[1] as ({Map<String, int> byId, Map<String, int> byTitle});

      if (mounted) {
        setState(() {
          if (supabaseBooks.isNotEmpty) {
            _allBooks = supabaseBooks.map((book) {
              final idKey = (book['id'] ?? '').toString().trim();
              final titleKey = (book['title'] ?? '').toString().trim().toLowerCase();
              final recordCount = borrowCounts.byId[idKey] ??
                  borrowCounts.byTitle[titleKey] ??
                  0;
              final circulation = _parseInt(book['circulation']);
              final total = _parseInt(book['total_copies']);
              final available = _parseInt(book['available_copies']);
              final activeOut = (total - available).clamp(0, total);
              final effectiveBorrowCount = [
                recordCount,
                circulation,
                activeOut,
              ].reduce((a, b) => a > b ? a : b);
              return {
                ...book,
                'borrow_count': effectiveBorrowCount,
              };
            }).toList();
          } else {
            _allBooks = List<Map<String, dynamic>>.from(_defaultBooks);
          }
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('MemberCatalog fetchBooks error: $e');
      if (mounted) {
        setState(() {
          _allBooks = List<Map<String, dynamic>>.from(_defaultBooks);
          _isLoading = false;
        });
      }
    }
  }

  int _parseInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value != null) return int.tryParse(value.toString().trim()) ?? 0;
    return 0;
  }

  int _getBorrowCount(Map<String, dynamic> book) {
    final direct = _parseInt(book['borrow_count']);
    if (direct > 0) return direct;
    final circulation = _parseInt(book['circulation']);
    if (circulation > 0) return circulation;
    final total = _parseInt(book['total_copies']);
    final available = _parseInt(book['available_copies']);
    return (total - available).clamp(0, total);
  }

  DateTime? _getCreatedAt(Map<String, dynamic> book) {
    final raw = (book['created_at'] ?? book['createdAt'] ?? '').toString().trim();
    if (raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  List<Map<String, dynamic>> get _filteredBooks {
    final filtered = _allBooks.where((book) {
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

      if (_selectedCategoryChip == 'All •') return true;
      if (_selectedCategoryChip == 'Popular') {
        return _getBorrowCount(book) > 0;
      }
      if (_selectedCategoryChip == 'New') {
        final createdAt = _getCreatedAt(book);
        if (createdAt == null) return true;
        return DateTime.now().difference(createdAt).inDays <= 30;
      }
      if (_selectedCategoryChip == 'Categories') return true;

      return category.contains(_selectedCategoryChip.toLowerCase());
    }).toList();

    if (_selectedCategoryChip == 'Popular' && _selectedCategory == null) {
      filtered.sort((a, b) => _getBorrowCount(b).compareTo(_getBorrowCount(a)));
    } else if (_selectedCategoryChip == 'New' && _selectedCategory == null) {
      filtered.sort((a, b) {
        final aDate = _getCreatedAt(a);
        final bDate = _getCreatedAt(b);
        if (aDate != null && bDate != null) {
          return bDate.compareTo(aDate);
        }
        if (bDate != null) return 1;
        if (aDate != null) return -1;
        return _parseInt(b['id']).compareTo(_parseInt(a['id']));
      });
    }

    return filtered;
  }

  int _countTotalCopies(List<Map<String, dynamic>> books) {
    return books.fold<int>(0, (sum, book) {
      final copies = book['total_copies'];
      if (copies is int) return sum + copies;
      if (copies is String) return sum + (int.tryParse(copies) ?? 0);
      return sum;
    });
  }

  int get _totalCopiesCount {
    return _allBooks.fold<int>(0, (sum, book) {
      final copies = book['total_copies'];
      if (copies is int) return sum + copies;
      if (copies is String) return sum + (int.tryParse(copies) ?? 0);
      return sum;
    });
  }

  @override
  Widget build(BuildContext context) {
    final booksToDisplay = _filteredBooks;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? null : Colors.blue.shade50,
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          },
        ),
        title: Row(
          children: [
            Icon(Icons.local_library, color: Colors.blue.shade700, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'SMART LIBRARY',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'ENDLESS READING',
                    style: TextStyle(
                      color: Colors.grey.shade600,
                      fontSize: 9,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        backgroundColor: isDark ? null : Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.grey),
            tooltip: 'Refresh Catalog',
            onPressed: _loadBooks,
          ),
          const DarkModeToggleButton(),
          IconButton(
            icon: Icon(Icons.notifications_none, color: Colors.red.shade400, size: 22),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MemberNotificationScreen()),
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
              // Header Section (Quota button removed)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Library Catalog',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Explore, borrow, and reserve books from the collection',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Search Bar
              TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                onSubmitted: (val) {
                  setState(() {
                    _searchQuery = val.trim().toLowerCase();
                  });
                  FocusScope.of(context).unfocus();
                },
                onChanged: (val) {
                  setState(() {
                    _searchQuery = val.trim().toLowerCase();
                  });
                },
                decoration: InputDecoration(
                  hintText: 'Search by Title, Author, or ISBN...',
                  hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 13),
                  prefixIcon: IconButton(
                    icon: Icon(Icons.search, color: Colors.blue.shade700),
                    onPressed: () {
                      setState(() {
                        _searchQuery = _searchController.text.trim().toLowerCase();
                      });
                      FocusScope.of(context).unfocus();
                    },
                  ),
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
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
                ),
              ),
              const SizedBox(height: 16),

              // Category Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildChip(
                      'All •',
                      _selectedCategoryChip == 'All •' && _selectedCategory == null,
                      onTap: () {
                        setState(() {
                          _selectedCategoryChip = 'All •';
                          _selectedCategory = null;
                        });
                      },
                    ),
                    _buildChip(
                      _selectedCategory ?? 'Categories',
                      _selectedCategory != null || _selectedCategoryChip == 'Categories',
                      icon: Icons.category_outlined,
                      hasDropdown: true,
                      onTap: _showFilterBottomSheet,
                    ),
                    _buildChip(
                      'Popular',
                      _selectedCategoryChip == 'Popular' && _selectedCategory == null,
                      icon: Icons.trending_up,
                      onTap: () {
                        setState(() {
                          _selectedCategoryChip = 'Popular';
                          _selectedCategory = null;
                        });
                      },
                    ),
                    _buildChip(
                      'New',
                      _selectedCategoryChip == 'New' && _selectedCategory == null,
                      icon: Icons.fiber_new,
                      onTap: () {
                        setState(() {
                          _selectedCategoryChip = 'New';
                          _selectedCategory = null;
                        });
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Stock Count & Summary Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(color: Colors.blue.shade700, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            '${booksToDisplay.length} Titles  •  ${_countTotalCopies(booksToDisplay)} Copies',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: isDark ? Theme.of(context).cardColor : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Sort: Recent',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.blue.shade700,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(Icons.keyboard_arrow_down, size: 16, color: Colors.blue.shade700),
                      ],
                    ),
                  ),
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
                        _searchQuery.isNotEmpty
                            ? 'No matches for "$_searchQuery"'
                            : 'No books available in this category.',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: booksToDisplay.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 16),
                  itemBuilder: (context, index) {
                    final book = booksToDisplay[index];
                    return _buildDynamicBookCard(context, book);
                  },
                ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: 1, // Catalog selected
        selectedItemColor: Colors.blue.shade700,
        unselectedItemColor: Colors.grey,
        onTap: (index) {
          if (index == 0) {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const MemberDashboardScreen()));
          } else if (index == 2) {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const MemberHistoryScreen()));
          } else if (index == 3) {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const MemberNotificationScreen()));
          } else if (index == 4) {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const MemberProfileScreen()));
          }
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_outlined), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.menu_book), label: 'Catalog'),
          BottomNavigationBarItem(icon: Icon(Icons.book_outlined), label: 'My Books'),
          BottomNavigationBarItem(icon: Icon(Icons.notifications_none), label: 'Alerts'),
          BottomNavigationBarItem(icon: Icon(Icons.person_outline), label: 'Profile'),
        ],
      ),
    );
  }

  Widget _buildChip(
    String label,
    bool isSelected, {
    IconData? icon,
    bool hasDropdown = false,
    VoidCallback? onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.blue.shade700
              : (isDark ? Theme.of(context).cardColor : Colors.white),
          borderRadius: BorderRadius.circular(20),
          border: isSelected
              ? null
              : Border.all(
                  color: isDark ? Colors.grey.shade700 : Colors.grey.shade300,
                ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 14,
                color: isSelected
                    ? Colors.white
                    : (isDark ? Colors.grey.shade300 : Colors.grey.shade700),
              ),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                color: isSelected
                    ? Colors.white
                    : (isDark ? Colors.grey.shade300 : Colors.grey.shade700),
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
            if (hasDropdown) ...[
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down,
                size: 16,
                color: isSelected
                    ? Colors.white
                    : (isDark ? Colors.grey.shade300 : Colors.grey.shade700),
              ),
            ],
          ],
        ),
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
      builder: (ctx) => SafeArea(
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
                    color: Colors.grey.shade400,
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
                      color: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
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
                              _selectedCategoryChip = 'All •';
                            });
                            Navigator.pop(ctx);
                          },
                          child: Text(
                            'All Books',
                            style: TextStyle(
                              color: isDark ? Colors.lightBlue.shade300 : Colors.blue.shade700,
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
                    children: BookCategories.items.map((cat) {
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
                                  ? (isDark
                                      ? Colors.blue.shade900.withValues(alpha: 0.35)
                                      : Colors.blue.shade50)
                                  : (isDark
                                      ? Theme.of(context).scaffoldBackgroundColor
                                      : const Color(0xFFF8FAFC)),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected
                                    ? Colors.blue.shade700
                                    : (isDark ? Colors.grey.shade800 : Colors.grey.shade200),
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
                                        : (isDark
                                            ? Colors.blue.shade900.withValues(alpha: 0.4)
                                            : Colors.blue.shade50),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    cat.icon,
                                    size: 20,
                                    color: isSelected
                                        ? Colors.white
                                        : (isDark
                                            ? Colors.lightBlue.shade300
                                            : Colors.blue.shade700),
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
                                          color: isDark
                                              ? Colors.lightBlue.shade100
                                              : Colors.blue.shade900,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        cat.description,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: isDark
                                              ? Colors.grey.shade400
                                              : Colors.grey.shade600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (isSelected) ...[
                                  const SizedBox(width: 8),
                                  Icon(
                                    Icons.check_circle,
                                    color: Colors.blue.shade700,
                                    size: 20,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDynamicBookCard(BuildContext context, Map<String, dynamic> book) {
    final title = (book['title'] ?? 'Untitled Book').toString();
    final author = (book['author'] ?? 'Unknown Author').toString();
    final category = (book['category'] ?? 'General').toString();
    final shelf = (book['shelf_number'] ?? 'N/A').toString();

    final totalCopies = (book['total_copies'] ?? 1).toString();
    final availableCopies = (book['available_copies'] ?? totalCopies).toString();

    final availInt = int.tryParse(availableCopies) ?? 0;
    final isAvailable = availInt > 0;
    final statusText = isAvailable ? 'Available ($availableCopies Copies)' : 'Out of Stock • 0 Available';
    final statusColor = isAvailable ? Colors.green : Colors.orange.shade800;
    final actionButtonText = isAvailable ? 'Request' : 'Reserve';

    final coverImageUrl = book['cover_image_url'] as String?;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => MemberReservationScreen(book: book)),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? Theme.of(context).cardColor : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.blue.shade900.withAlpha(8),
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
                // Real Cover Thumbnail
                _buildCoverThumbnail(coverImageUrl),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: statusColor.withAlpha(25),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                statusText,
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                                style: TextStyle(
                                  color: statusColor,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            icon: Icon(Icons.bookmark_border, size: 18, color: Colors.grey.shade600),
                            onPressed: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Bookmarked "$title"')),
                              );
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: Colors.blue.shade900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      category,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: TextStyle(
                        color: Colors.blue.shade800,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Shelf: $shelf',
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
                ),
              ],
            ),
            const Divider(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: TextButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => MemberReservationScreen(book: book)),
                      );
                    },
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: Text(
                      'Details & Citations',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.blue.shade700,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    label: Icon(Icons.arrow_forward, size: 14, color: Colors.blue.shade700),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => MemberReservationScreen(book: book)),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isAvailable ? Colors.blue.shade700 : Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: isAvailable ? BorderSide.none : BorderSide(color: Colors.blue.shade700),
                    ),
                  ),
                  child: Text(
                    actionButtonText,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: isAvailable ? Colors.white : Colors.blue.shade700,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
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
        color: Colors.blue.shade100.withAlpha(120),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(Icons.menu_book, color: Colors.blue.shade700, size: 28),
    );
  }
}
