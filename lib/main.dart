import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWeb;
  }
  runApp(const MyLibraryApp());
}

// ==================== MODEL ====================

class Book {
  final int? id;
  final String title;
  final String author;
  final int pages;
  final String genre;
  final bool isRead;
  final DateTime addedDate;

  Book({
    this.id,
    required this.title,
    required this.author,
    required this.pages,
    required this.genre,
    this.isRead = false,
    required this.addedDate,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'author': author,
      'pages': pages,
      'genre': genre,
      'isRead': isRead ? 1 : 0,
      'addedDate': addedDate.toIso8601String(),
    };
  }

  factory Book.fromMap(Map<String, dynamic> map) {
    return Book(
      id: map['id'],
      title: map['title'],
      author: map['author'],
      pages: map['pages'],
      genre: map['genre'],
      isRead: map['isRead'] == 1,
      addedDate: DateTime.parse(map['addedDate']),
    );
  }
}

// ================= DATABASE ====================

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await initDB();
    return _database!;
  }

  Future<Database> initDB() async {
    final path = kIsWeb
        ? 'library.db'
        : p.join(await getDatabasesPath(), 'library.db');

    return await openDatabase(
      path,
      version: 1,
      onCreate: createDB,
    );
  }

  Future<void> createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE books (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        author TEXT NOT NULL,
        pages INTEGER NOT NULL,
        genre TEXT NOT NULL,
        isRead INTEGER NOT NULL,
        addedDate TEXT NOT NULL
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_author ON books(author)',
    );
  }
}

// ================= REPOSITORY ====================

class BookRepository {
  final DatabaseHelper _helper = DatabaseHelper.instance;

  Future<int> insert(Book book) async {
    final db = await _helper.database;
    return await db.insert('books', book.toMap());
  }

  Future<List<Book>> getAll() async {
    final db = await _helper.database;
    final maps = await db.query(
      'books',
      orderBy: 'addedDate DESC',
    );

    return maps.map((map) => Book.fromMap(map)).toList();
  }

  Future<int> updateReadStatus(int id, bool isRead) async {
    final db = await _helper.database;
    return await db.update(
      'books',
      {'isRead': isRead ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> delete(int id) async {
    final db = await _helper.database;
    return await db.delete(
      'books',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<Book>> searchByAuthor(String query) async {
    final db = await _helper.database;
    final maps = await db.query(
      'books',
      where: 'author LIKE ?',
      whereArgs: ['%$query%'],
      orderBy: 'addedDate DESC',
    );

    return maps.map((map) => Book.fromMap(map)).toList();
  }

  Future<List<Book>> getStatistics() async {
    return getAll();
  }
}

// ================= APPLICATION ====================

class MyLibraryApp extends StatelessWidget {
  const MyLibraryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'My Library',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.indigo,
        ),
        useMaterial3: true,
      ),
      home: const LibraryScreen(),
    );
  }
}

// ================= MAIN SCREEN ====================

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final BookRepository repository = BookRepository();

  List<Book> books = [];
  String searchQuery = '';
  String filter = 'all';
  int totalBooks = 0;
  int readBooks = 0;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    loadBooks();
  }

  Future<void> loadBooks() async {
    try {
      final allBooks = await repository.getAll();

      if (!mounted) return;

      setState(() {
        books = allBooks;
        totalBooks = allBooks.length;
        readBooks = allBooks.where((b) => b.isRead).length;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Помилка бази даних: $e')),
      );
    }
  }

  List<Book> get filteredBooks {
    return books.where((book) {
      final matchesSearch =
          book.author.toLowerCase().contains(searchQuery.toLowerCase());

      final matchesFilter = filter == 'all' ||
          (filter == 'read' && book.isRead) ||
          (filter == 'unread' && !book.isRead);

      return matchesSearch && matchesFilter;
    }).toList();
  }

  Future<void> addBook() async {
    final titleController = TextEditingController();
    final authorController = TextEditingController();
    final pagesController = TextEditingController();

    String genre = 'Фантастика';

    final result = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Нова книга'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleController,
                      decoration: const InputDecoration(
                        labelText: 'Назва книги',
                      ),
                    ),
                    TextField(
                      controller: authorController,
                      decoration: const InputDecoration(
                        labelText: 'Автор',
                      ),
                    ),
                    TextField(
                      controller: pagesController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Кількість сторінок',
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: genre,
                      decoration: const InputDecoration(
                        labelText: 'Жанр',
                      ),
                      items: [
                        'Фантастика',
                        'Роман',
                        'Детектив',
                        'Історія',
                        'Навчальна',
                        'Інше',
                      ].map((g) {
                        return DropdownMenuItem(
                          value: g,
                          child: Text(g),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => genre = value);
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Скасувати'),
                ),
                FilledButton(
                  onPressed: () {
                    final pages = int.tryParse(pagesController.text);

                    if (titleController.text.trim().isEmpty ||
                        authorController.text.trim().isEmpty ||
                        pages == null ||
                        pages <= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Заповніть усі поля правильно'),
                        ),
                      );
                      return;
                    }

                    Navigator.pop(context, true);
                  },
                  child: const Text('Додати'),
                ),
              ],
            );
          },
        );
      },
    );

    if (result == true) {
      try {
        await repository.insert(
          Book(
            title: titleController.text.trim(),
            author: authorController.text.trim(),
            pages: int.parse(pagesController.text),
            genre: genre,
            addedDate: DateTime.now(),
          ),
        );

        await loadBooks();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не вдалося додати книгу: $e')),
        );
      }
    }

    titleController.dispose();
    authorController.dispose();
    pagesController.dispose();
  }

  Future<void> toggleRead(Book book) async {
    try {
      await repository.updateReadStatus(book.id!, !book.isRead);
      await loadBooks();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Помилка: $e')),
      );
    }
  }

  Future<void> deleteBook(Book book) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Видалити книгу?'),
        content: Text('Ви дійсно хочете видалити "${book.title}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Скасувати'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Видалити'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await repository.delete(book.id!);
      await loadBooks();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Library'),
        centerTitle: true,
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          Column(
                            children: [
                              const Icon(Icons.library_books, size: 30),
                              Text(
                                '$totalBooks',
                                style: const TextStyle(
                                  fontSize: 23,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const Text('Усього книг'),
                            ],
                          ),
                          Column(
                            children: [
                              const Icon(
                                Icons.menu_book,
                                size: 30,
                                color: Colors.green,
                              ),
                              Text(
                                '$readBooks',
                                style: const TextStyle(
                                  fontSize: 23,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const Text('Прочитано'),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Пошук за автором...',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) {
                      setState(() => searchQuery = value);
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: DropdownButtonFormField<String>(
                    value: filter,
                    decoration: const InputDecoration(
                      labelText: 'Фільтр книг',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'all',
                        child: Text('Усі книги'),
                      ),
                      DropdownMenuItem(
                        value: 'read',
                        child: Text('Прочитані'),
                      ),
                      DropdownMenuItem(
                        value: 'unread',
                        child: Text('Непрочитані'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => filter = value);
                      }
                    },
                  ),
                ),
                Expanded(
                  child: filteredBooks.isEmpty
                      ? const Center(
                          child: Text('Книг поки немає'),
                        )
                      : ListView.builder(
                          itemCount: filteredBooks.length,
                          itemBuilder: (context, index) {
                            final book = filteredBooks[index];

                            return Card(
                              margin: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              child: ListTile(
                                leading: CircleAvatar(
                                  child: Icon(
                                    book.isRead
                                        ? Icons.check
                                        : Icons.book,
                                  ),
                                ),
                                title: Text(
                                  book.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                subtitle: Text(
                                  '${book.author}\n'
                                  '${book.genre} • ${book.pages} стор. • '
                                  '${book.addedDate.day.toString().padLeft(2, '0')}.'
                                  '${book.addedDate.month.toString().padLeft(2, '0')}.'
                                  '${book.addedDate.year}',
                                ),
                                isThreeLine: true,
                                trailing: PopupMenuButton<String>(
                                  onSelected: (value) {
                                    if (value == 'status') {
                                      toggleRead(book);
                                    } else if (value == 'delete') {
                                      deleteBook(book);
                                    }
                                  },
                                  itemBuilder: (context) => [
                                    PopupMenuItem(
                                      value: 'status',
                                      child: Text(
                                        book.isRead
                                            ? 'Позначити непрочитаною'
                                            : 'Позначити прочитаною',
                                      ),
                                    ),
                                    const PopupMenuItem(
                                      value: 'delete',
                                      child: Text('Видалити'),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: addBook,
        icon: const Icon(Icons.add),
        label: const Text('Додати книгу'),
      ),
    );
  }
}