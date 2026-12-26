import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:smart_library/constants/book_categories.dart';
import 'package:smart_library/services/supabase_service.dart';

class AddBookScreen extends StatefulWidget {
  final Future<void> Function(Map<String, dynamic>)? onSave;
  final Future<void> Function(dynamic id, Map<String, dynamic> updates)?
      onUpdate;
  final Future<void> Function(dynamic id)? onDelete;
  final Map<String, dynamic>? initialBook;

  const AddBookScreen({
    super.key,
    this.onSave,
    this.onUpdate,
    this.onDelete,
    this.initialBook,
  });

  @override
  State<AddBookScreen> createState() => _AddBookScreenState();
}

class _AddBookScreenState extends State<AddBookScreen> {
  final _formKey = GlobalKey<FormState>();

  final _titleController = TextEditingController();
  final _authorController = TextEditingController();
  final _isbnController = TextEditingController();
  final _publisherController = TextEditingController();
  final _yearController = TextEditingController();
  final _copiesController = TextEditingController(text: '1');
  final _shelfController = TextEditingController();
  final _descriptionController = TextEditingController();

  XFile? _coverImage;
  Uint8List? _coverImageBytes;
  String? _existingCoverUrl;
  bool _coverRemoved = false;
  String? _selectedCategory;
  String? _legacyCategory;
  int _existingCirculation = 0;
  bool _isSaving = false;

  bool get _isEditMode => widget.initialBook != null;

  final Color primaryBlue = const Color(0xFF2467A5);
  final Color lightBlue = const Color(0xFFE8F5FC);
  final Color textColor = const Color(0xFF244D75);

  @override
  void initState() {
    super.initState();
    final book = widget.initialBook;
    if (book != null) {
      _titleController.text = (book['title'] ?? '').toString();
      _authorController.text = (book['author'] ?? '').toString();
      _isbnController.text = (book['isbn'] ?? '').toString();
      _publisherController.text = (book['publisher'] ?? '').toString();
      _yearController.text = (book['publication_year'] ?? '').toString();
      _copiesController.text = (book['total_copies'] ?? 1).toString();
      _shelfController.text = (book['shelf_number'] ?? '').toString();
      _descriptionController.text = (book['description'] ?? '').toString();

      final rawCirculation = book['circulation'];
      if (rawCirculation is int) {
        _existingCirculation = rawCirculation;
      } else if (rawCirculation != null) {
        _existingCirculation = int.tryParse(rawCirculation.toString()) ?? 0;
      }

      final coverUrl = (book['cover_image_url'] ?? '').toString().trim();
      if (coverUrl.isNotEmpty) {
        _existingCoverUrl = coverUrl;
      }

      final rawCategory = (book['category'] ?? '').toString().trim();
      final matched = BookCategories.matchStandardCategory(rawCategory);
      if (matched != null) {
        _selectedCategory = matched;
      } else if (rawCategory.isNotEmpty) {
        _legacyCategory = rawCategory;
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _authorController.dispose();
    _isbnController.dispose();
    _publisherController.dispose();
    _yearController.dispose();
    _copiesController.dispose();
    _shelfController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  InputDecoration _inputDecoration(
    String hint, {
    IconData? icon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        color: Colors.grey.shade500,
        fontSize: 14,
      ),
      prefixIcon: icon != null
          ? Icon(icon, color: primaryBlue, size: 20)
          : null,
      filled: true,
      fillColor: const Color(0xFFF8FBFE),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 16,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade200),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade200),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: primaryBlue, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.red),
      ),
    );
  }

  Widget _buildLabel(String label, {bool required = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: RichText(
        text: TextSpan(
          text: label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
          children: [
            if (required)
              const TextSpan(
                text: ' *',
                style: TextStyle(color: Colors.red),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField({
    required String label,
    required String hint,
    required TextEditingController controller,
    bool required = false,
    IconData? icon,
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(label, required: required),
        TextFormField(
          controller: controller,
          maxLines: maxLines,
          keyboardType: keyboardType,
          style: const TextStyle(fontSize: 14),
          decoration: _inputDecoration(hint, icon: icon),
          validator: validator ??
              (required
                  ? (value) {
                      if (value == null || value.trim().isEmpty) {
                        return '$label is required';
                      }
                      return null;
                    }
                  : null),
        ),
      ],
    );
  }

  Widget _buildSection({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.blue.withOpacity(0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: lightBlue,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: primaryBlue, size: 21),
              ),
              const SizedBox(width: 12),
              Text(
                title,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          ...children,
        ],
      ),
    );
  }

  bool get _hasCoverPreview =>
      _coverImageBytes != null ||
      (!_coverRemoved &&
          _existingCoverUrl != null &&
          _existingCoverUrl!.isNotEmpty);

  Widget _buildCoverPreviewContent() {
    if (_coverImageBytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Image.memory(
          _coverImageBytes!,
          width: double.infinity,
          height: 190,
          fit: BoxFit.cover,
        ),
      );
    }

    final existingUrl = _existingCoverUrl;
    if (!_coverRemoved && existingUrl != null && existingUrl.isNotEmpty) {
      if (existingUrl.startsWith('http://') ||
          existingUrl.startsWith('https://')) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: Image.network(
            existingUrl,
            width: double.infinity,
            height: 190,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _buildEmptyCoverPlaceholder(),
          ),
        );
      }
      if (existingUrl.startsWith('data:image')) {
        try {
          final commaIndex = existingUrl.indexOf(',');
          final base64Data = commaIndex != -1
              ? existingUrl.substring(commaIndex + 1)
              : existingUrl;
          final bytes = base64Decode(base64Data);
          return ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: Image.memory(
              bytes,
              width: double.infinity,
              height: 190,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _buildEmptyCoverPlaceholder(),
            ),
          );
        } catch (_) {
          return _buildEmptyCoverPlaceholder();
        }
      }
    }

    return _buildEmptyCoverPlaceholder();
  }

  Widget _buildEmptyCoverPlaceholder() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: lightBlue,
            borderRadius: BorderRadius.circular(50),
          ),
          child: Icon(
            Icons.cloud_upload_outlined,
            color: primaryBlue,
            size: 32,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Upload Book Cover',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: textColor,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          'Tap to select an image from gallery',
          style: TextStyle(
            color: Colors.grey.shade500,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          'JPG, PNG supported',
          style: TextStyle(
            color: Colors.grey.shade400,
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  Widget _buildBookCoverUpload() {
    return Stack(
      children: [
        InkWell(
          onTap: _pickCoverImage,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: double.infinity,
            height: 190,
            decoration: BoxDecoration(
              color: const Color(0xFFF8FBFE),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: primaryBlue.withValues(alpha: 0.35),
                width: 1.2,
              ),
            ),
            child: _buildCoverPreviewContent(),
          ),
        ),
        if (_hasCoverPreview)
          Positioned(
            top: 8,
            right: 8,
            child: IconButton.filled(
              tooltip: 'Remove cover image',
              onPressed: _removeCoverImage,
              icon: const Icon(Icons.close),
            ),
          ),
      ],
    );
  }

  Future<void> _pickCoverImage() async {
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 600,
        maxHeight: 900,
        imageQuality: 70,
      );
      if (image == null) return;

      final bytes = await image.readAsBytes();
      if (!mounted) return;
      setState(() {
        _coverImage = image;
        _coverImageBytes = bytes;
        _coverRemoved = false;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to select cover image: $e')),
      );
    }
  }

  void _removeCoverImage() {
    setState(() {
      _coverImage = null;
      _coverImageBytes = null;
      _existingCoverUrl = null;
      _coverRemoved = true;
    });
  }

  Future<bool> _verifyAdminPermission() async {
    if (Firebase.apps.isEmpty) return true;
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return true;

    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .get();
      final role =
          (userDoc.data()?['role'] ?? '').toString().toLowerCase().trim();
      if (role.isNotEmpty && role != 'admin') {
        if (!mounted) return false;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Access Denied: Only administrators have permission to manage books.',
            ),
            backgroundColor: Colors.red,
          ),
        );
        return false;
      }
    } catch (authErr) {
      debugPrint('Role verification check: $authErr');
    }
    return true;
  }

  Future<void> _saveBook() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_selectedCategory == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a category')),
      );
      return;
    }

    final copies = int.tryParse(_copiesController.text.trim());

    if (copies == null || copies <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Total copies must be greater than zero'),
        ),
      );
      return;
    }

    if (_isEditMode && copies < _existingCirculation) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Total copies cannot be less than currently borrowed copies ($_existingCirculation).',
          ),
        ),
      );
      return;
    }

    final yearText = _yearController.text.trim();
    int? parsedYear;

    if (yearText.isNotEmpty) {
      parsedYear = int.tryParse(yearText);
      if (parsedYear == null ||
          parsedYear < 1000 ||
          parsedYear > DateTime.now().year + 1) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter a valid publication year')),
        );
        return;
      }
    }

    // Validate ISBN format if provided
    final isbn = _isbnController.text.trim();
    if (isbn.isNotEmpty) {
      final cleanIsbn = isbn.replaceAll(RegExp(r'[-\s]'), '');
      if (cleanIsbn.length != 10 && cleanIsbn.length != 13) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please enter a valid 10 or 13-digit ISBN format.'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
    }

    setState(() => _isSaving = true);

    try {
      final isAllowed = await _verifyAdminPermission();
      if (!isAllowed) {
        if (mounted) setState(() => _isSaving = false);
        return;
      }

      final bookId = widget.initialBook?['id'];
      if (_isEditMode &&
          widget.onUpdate == null &&
          (bookId == null || bookId.toString().startsWith('seed_'))) {
        if (!mounted) return;
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Sample preview books cannot be edited directly. Add a book to Supabase first.',
            ),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      // Check for duplicate ISBN if provided
      if (isbn.isNotEmpty) {
        final isbnExists = await SupabaseService.checkIsbnExists(
          isbn,
          excludeId: _isEditMode ? bookId : null,
        );
        if (isbnExists) {
          if (!mounted) return;
          setState(() => _isSaving = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('A book with ISBN "$isbn" already exists in the catalog.'),
              backgroundColor: Colors.red.shade700,
            ),
          );
          return;
        }
      }

      String? coverImageUrl;
      if (_coverImageBytes != null && _coverImage != null) {
        final name = _coverImage!.name;
        final extensionIndex = name.lastIndexOf('.');
        final extension = extensionIndex == -1
            ? 'jpg'
            : name.substring(extensionIndex + 1).toLowerCase();
        try {
          coverImageUrl = await SupabaseService.uploadBookCover(
            _coverImageBytes!,
            extension,
          );
        } catch (e, stackTrace) {
          debugPrint('Book cover upload to storage failed: $e\n$stackTrace');
        }

        // Fallback: If storage upload returns null, encode as Base64 data URI so image is preserved
        if (coverImageUrl == null) {
          final base64String = base64Encode(_coverImageBytes!);
          coverImageUrl = 'data:image/$extension;base64,$base64String';
        }
      }

      final availableCopies =
          _isEditMode ? (copies - _existingCirculation).clamp(0, copies) : copies;

      final bookData = <String, dynamic>{
        'title': _titleController.text.trim(),
        'author': _authorController.text.trim(),
        'isbn': isbn.isEmpty ? null : isbn,
        'publisher': _publisherController.text.trim().isEmpty
            ? null
            : _publisherController.text.trim(),
        'category': _selectedCategory,
        'publication_year':
            parsedYear?.toString() ?? (yearText.isEmpty ? null : yearText),
        'total_copies': copies,
        'available_copies': availableCopies,
        'circulation': _isEditMode ? _existingCirculation : 0,
        'shelf_number': _shelfController.text.trim(),
        'description': _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
      };
      if (coverImageUrl != null) {
        bookData['cover_image_url'] = coverImageUrl;
      } else if (_isEditMode && _coverRemoved) {
        bookData['cover_image_url'] = null;
      }

      if (_isEditMode) {
        if (widget.onUpdate != null) {
          await widget.onUpdate!(bookId, bookData);
        } else {
          await SupabaseService.updateBook(bookId, bookData);
        }
      } else {
        if (widget.onSave != null) {
          await widget.onSave!(bookData);
        } else {
          await SupabaseService.insertBook(bookData);
        }
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEditMode
                ? 'Book updated successfully!'
                : 'Book added to catalog successfully!',
          ),
          backgroundColor: Colors.green,
        ),
      );

      if (Navigator.canPop(context)) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (!mounted) return;

      final errorMsg = e.toString();
      String displayError = 'Failed to save book: $errorMsg';
      if (errorMsg.contains('PGRST205') || errorMsg.contains('Could not find the table')) {
        displayError =
            'Supabase table "books" not found. Please run "supabase_schema.sql" in your Supabase SQL Editor.';
      } else if (errorMsg.contains('42501') || errorMsg.contains('permission denied')) {
        displayError =
            'Database permission denied. Please run the GRANT query in Supabase SQL Editor.';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(displayError),
          backgroundColor: Colors.red.shade700,
          duration: const Duration(seconds: 5),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _deleteCurrentBook() async {
    final book = widget.initialBook;
    if (book == null) return;
    final bookId = book['id'];
    final title = (book['title'] ?? _titleController.text.trim()).toString();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete Book', style: TextStyle(color: textColor)),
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

    if (widget.onDelete == null &&
        (bookId == null || bookId.toString().startsWith('seed_'))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sample preview books cannot be deleted from Supabase.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final isAllowed = await _verifyAdminPermission();
      if (!isAllowed) {
        if (mounted) setState(() => _isSaving = false);
        return;
      }

      if (widget.onDelete != null) {
        await widget.onDelete!(bookId);
      } else {
        await SupabaseService.deleteBook(bookId);
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('"$title" deleted successfully.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
      if (Navigator.canPop(context)) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to delete book: $e'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFE8F5FC),
      appBar: AppBar(
        backgroundColor: const Color(0xFFE8F5FC),
        foregroundColor: textColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SMART LIBRARY',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            Text(
              'ENDLESS READING',
              style: TextStyle(
                fontSize: 10,
                color: Colors.grey.shade600,
                letterSpacing: 1,
              ),
            ),
          ],
        ),
        actions: [
          if (_isEditMode)
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              tooltip: 'Delete Book',
              onPressed: _isSaving ? null : _deleteCurrentBook,
            ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 15, 20, 30),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isEditMode ? 'Edit Book' : 'Add New Book',
                  style: TextStyle(
                    fontSize: 27,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _isEditMode
                      ? 'Update book details in your library inventory'
                      : 'Add a new book to your library inventory',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade600,
                  ),
                ),
                const SizedBox(height: 22),

                // Book Information
                _buildSection(
                  title: 'Book Information',
                  icon: Icons.menu_book_rounded,
                  children: [
                    _buildLabel('Book Cover'),
                    _buildBookCoverUpload(),
                    const SizedBox(height: 20),

                    _buildTextField(
                      label: 'Book Title',
                      hint: 'Enter book title',
                      controller: _titleController,
                      required: true,
                      icon: Icons.book_outlined,
                    ),
                    const SizedBox(height: 18),

                    _buildTextField(
                      label: 'Author Name',
                      hint: 'Enter author name',
                      controller: _authorController,
                      required: true,
                      icon: Icons.person_outline,
                    ),
                    const SizedBox(height: 18),

                    _buildTextField(
                      label: 'ISBN',
                      hint: 'Enter ISBN number (optional)',
                      controller: _isbnController,
                      icon: Icons.qr_code,
                      validator: (value) {
                        if (value != null && value.trim().isNotEmpty) {
                          final clean = value.replaceAll(RegExp(r'[-\s]'), '');
                          if (clean.length != 10 && clean.length != 13) {
                            return 'Enter a valid 10 or 13-digit ISBN';
                          }
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 18),

                    _buildTextField(
                      label: 'Publisher',
                      hint: 'Enter publisher name',
                      controller: _publisherController,
                      icon: Icons.business_outlined,
                    ),
                    const SizedBox(height: 18),

                    _buildLabel('Category', required: true),
                    DropdownButtonFormField<String>(
                      initialValue: _selectedCategory,
                      isExpanded: true,
                      decoration: _inputDecoration(
                        'Select book category',
                        icon: Icons.category_outlined,
                      ),
                      items: BookCategories.items.map((category) {
                        return DropdownMenuItem<String>(
                          value: category.name,
                          child: Row(
                            children: [
                              Icon(category.icon, size: 18, color: primaryBlue),
                              const SizedBox(width: 10),
                              Text(
                                category.name,
                                style: const TextStyle(fontSize: 14),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setState(() {
                          _selectedCategory = value;
                        });
                      },
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please select a category';
                        }
                        return null;
                      },
                    ),
                    if (_legacyCategory != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.amber.shade200),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 16,
                              color: Colors.amber.shade900,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Existing category: "$_legacyCategory". Select one of the 6 standard categories to update it.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.amber.shade900,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),

                    _buildTextField(
                      label: 'Publication Year',
                      hint: 'e.g. 2024',
                      controller: _yearController,
                      keyboardType: TextInputType.number,
                      icon: Icons.calendar_today_outlined,
                    ),
                    const SizedBox(height: 18),

                    _buildTextField(
                      label: 'Description',
                      hint: 'Write a short book description',
                      controller: _descriptionController,
                      maxLines: 4,
                    ),
                  ],
                ),

                const SizedBox(height: 18),

                // Inventory Information
                _buildSection(
                  title: 'Inventory Information',
                  icon: Icons.inventory_2_outlined,
                  children: [
                    _buildTextField(
                      label: 'Total Copies',
                      hint: 'Enter number of copies',
                      controller: _copiesController,
                      required: true,
                      keyboardType: TextInputType.number,
                      icon: Icons.library_books_outlined,
                      validator: (value) {
                        final number = int.tryParse(value ?? '');
                        if (number == null || number <= 0) {
                          return 'Enter a valid number of copies';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 18),

                    _buildTextField(
                      label: 'Shelf Number',
                      hint: 'e.g. CS-B2-04',
                      controller: _shelfController,
                      required: true,
                      icon: Icons.shelves,
                    ),
                    const SizedBox(height: 15),

                    Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: lightBlue,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline,
                            color: primaryBlue,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'New books will initially have 0 borrowed copies. '
                              'All copies will be available in the library.',
                              style: TextStyle(
                                fontSize: 12,
                                color: textColor,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 25),

                // Action Buttons
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: _isSaving ? null : _saveBook,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 19,
                            height: 19,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(Icons.save_outlined),
                    label: Text(
                      _isSaving
                          ? 'Saving...'
                          : (_isEditMode ? 'Update Book' : 'Save Book'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryBlue,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.grey,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 2,
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: OutlinedButton(
                    onPressed: _isSaving
                        ? null
                        : () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: primaryBlue,
                      side: BorderSide(color: primaryBlue),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                if (_isEditMode) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: OutlinedButton.icon(
                      onPressed: _isSaving ? null : _deleteCurrentBook,
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      label: const Text(
                        'Delete Book',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Colors.red,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red,
                        side: BorderSide(color: Colors.red.shade300),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}