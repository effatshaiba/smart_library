import 'dart:convert';
import 'package:flutter/material.dart';
import 'member_dashboard.dart';
import 'member_book_catalog.dart';
import 'member_borrowing_history.dart';
import 'member_profile.dart';
import 'placeholder_screen.dart';
import 'screens/shared/notifications_screen.dart';

class MemberReservationScreen extends StatelessWidget {
  final Map<String, dynamic>? book;

  const MemberReservationScreen({super.key, this.book});

  @override
  Widget build(BuildContext context) {
    final title = book?['title'] ?? 'Clean Architecture';
    final author = book?['author'] ?? 'Sarah Jenkins';
    final category = book?['category'] ?? 'Software Engineering';
    final shelf = (book?['shelf_number'] ?? 'SE-A1-12').toString();
    final isbn = (book?['isbn'] ?? '978-0134494166').toString();
    final publisher = (book?['publisher'] ?? 'Prentice Hall').toString();
    final year = (book?['publication_year'] ?? '2017').toString();
    final totalCopies = (book?['total_copies'] ?? 1).toString();
    final availableCopies = (book?['available_copies'] ?? totalCopies).toString();
    final description = (book?['description'] ??
            'A comprehensive guide to software structure, design patterns, and clean code craftsmanship in modern applications.')
        .toString();
    final coverImageUrl = book?['cover_image_url'] as String?;

    final availInt = int.tryParse(availableCopies) ?? 0;
    final isAvailable = availInt > 0;

    return Scaffold(
      backgroundColor: Colors.blue.shade50,
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Colors.blue.shade900),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          },
        ),
        title: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.local_library, color: Colors.blue.shade700, size: 20),
            const SizedBox(width: 6),
            Text(
              'SMART LIBRARY',
              style: TextStyle(
                color: Colors.blue.shade900,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(Icons.share_outlined, color: Colors.blue.shade900, size: 20),
            tooltip: 'Share Book Details',
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Sharing "$title"')),
              );
            },
          ),
          IconButton(
            icon: Icon(Icons.nightlight_round, color: Colors.grey.shade700, size: 20),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const PlaceholderScreen(title: 'Dark Mode Settings'),
                ),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const SizedBox(height: 10),

            // Book Card Container (Cover View)
            _buildBookCoverCard(coverImageUrl, title, author, category),
            const SizedBox(height: 24),

            // Book Details Text Section
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Colors.blue.shade900,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              author,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
            ),
            const SizedBox(height: 12),

            // Availability Badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: isAvailable ? Colors.green.shade50 : Colors.orange.shade50,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isAvailable ? Colors.green.shade200 : Colors.orange.shade200,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.circle,
                    size: 8,
                    color: isAvailable ? Colors.green.shade700 : Colors.orange.shade800,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isAvailable
                        ? 'Available • $availableCopies of $totalCopies Copies'
                        : 'Out of Stock • In Circulation',
                    style: TextStyle(
                      color: isAvailable ? Colors.green.shade800 : Colors.orange.shade800,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Key Attributes Table
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.blue.shade900.withAlpha(8),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  _buildDetailRow(Icons.category_outlined, 'Category', category),
                  const Divider(height: 16),
                  _buildDetailRow(Icons.location_on_outlined, 'Shelf Location', shelf),
                  const Divider(height: 16),
                  _buildDetailRow(Icons.qr_code_2, 'ISBN', isbn),
                  const Divider(height: 16),
                  _buildDetailRow(Icons.business_outlined, 'Publisher', publisher),
                  const Divider(height: 16),
                  _buildDetailRow(Icons.calendar_today_outlined, 'Publication Year', year),
                  const Divider(height: 16),
                  _buildDetailRow(
                    Icons.inventory_2_outlined,
                    'Copies Status',
                    '$availableCopies Available / $totalCopies Total',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Description Section
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.blue.shade900.withAlpha(8),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Book Description',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Colors.blue.shade900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    description,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: Colors.grey.shade700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Action Button (Borrow or Reserve)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  final actionMessage = isAvailable
                      ? 'Borrow request placed for "$title"!'
                      : 'Reservation confirmed for "$title"! We will notify you when available.';
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Row(
                        children: [
                          const Icon(Icons.check_circle, color: Colors.white),
                          const SizedBox(width: 8),
                          Expanded(child: Text(actionMessage)),
                        ],
                      ),
                      backgroundColor: isAvailable ? Colors.green.shade700 : Colors.blue.shade800,
                    ),
                  );
                  if (Navigator.canPop(context)) {
                    Navigator.pop(context);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: isAvailable ? Colors.blue.shade700 : Colors.orange.shade800,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 2,
                ),
                icon: Icon(
                  isAvailable ? Icons.book_outlined : Icons.bookmark_border,
                  color: Colors.white,
                  size: 20,
                ),
                label: Text(
                  isAvailable ? 'Request / Borrow This Book' : 'Reserve This Book',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '14-day borrowing rules apply upon pickup at circulation desk',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
            ),
            const SizedBox(height: 20),
          ],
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
          } else if (index == 1) {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const MemberCatalogScreen()));
          } else if (index == 2) {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const MemberHistoryScreen()));
          } else if (index == 3) {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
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

  Widget _buildBookCoverCard(
    String? coverImageUrl,
    String title,
    String author,
    String category,
  ) {
    if (coverImageUrl != null && coverImageUrl.isNotEmpty) {
      if (coverImageUrl.startsWith('http://') || coverImageUrl.startsWith('https://')) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            width: 220,
            height: 310,
            decoration: BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(30),
                  blurRadius: 12,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Image.network(
              coverImageUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _buildFallbackNavyCover(title, author, category),
            ),
          ),
        );
      } else if (coverImageUrl.startsWith('data:image')) {
        try {
          final commaIndex = coverImageUrl.indexOf(',');
          final base64Data = commaIndex != -1 ? coverImageUrl.substring(commaIndex + 1) : coverImageUrl;
          final bytes = base64Decode(base64Data);
          return ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Container(
              width: 220,
              height: 310,
              decoration: BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(30),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Image.memory(
                bytes,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _buildFallbackNavyCover(title, author, category),
              ),
            ),
          );
        } catch (_) {
          return _buildFallbackNavyCover(title, author, category);
        }
      }
    }
    return _buildFallbackNavyCover(title, author, category);
  }

  Widget _buildFallbackNavyCover(String title, String author, String category) {
    return Container(
      width: 240,
      height: 320,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF102A43),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 12,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                category.toUpperCase(),
                style: TextStyle(
                  color: Colors.blue.shade200,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
              Icon(Icons.auto_stories, color: Colors.blue.shade200, size: 18),
            ],
          ),
          const Spacer(),
          Text(
            title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'By $author',
            style: TextStyle(color: Colors.grey.shade300, fontSize: 12),
          ),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white12,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'SMART LIBRARY',
                  style: TextStyle(color: Colors.grey.shade400, fontSize: 9, fontWeight: FontWeight.bold),
                ),
              ),
              const CircleAvatar(
                radius: 12,
                backgroundColor: Colors.white24,
                child: Icon(Icons.school, color: Colors.white, size: 14),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, color: Colors.blue.shade700, size: 18),
        const SizedBox(width: 10),
        Text(
          label,
          style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
        ),
        const Spacer(),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: Colors.blue.shade900,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }
}
