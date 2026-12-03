import '../../../core/database/database_helper.dart';
import '../../../core/security/encryption_helper.dart';
import '../models/note_model.dart';

class NoteService {
  NoteService({
    DatabaseHelper? databaseHelper,
    EncryptionHelper? encryptionHelper,
  }) : _databaseHelper = databaseHelper ?? DatabaseHelper.instance,
       _encryptionHelper = encryptionHelper ?? EncryptionHelper();

  final DatabaseHelper _databaseHelper;
  final EncryptionHelper _encryptionHelper;

  Future<int> createNote(
    String title,
    String plainContent,
    String pinOrPassword,
  ) async {
    final normalizedTitle = title.trim();
    if (normalizedTitle.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Judul catatan wajib diisi.');
    }
    if (plainContent.trim().isEmpty) {
      throw ArgumentError.value(
        plainContent,
        'plainContent',
        'Isi rahasia wajib diisi.',
      );
    }
    if (pinOrPassword.isEmpty) {
      throw ArgumentError.value(
        pinOrPassword,
        'pinOrPassword',
        'PIN atau password wajib diisi.',
      );
    }

    final salt = _encryptionHelper.generateRandomBase64(16);
    final iv = _encryptionHelper.generateRandomBase64(16);
    final encryptedContent = _encryptionHelper.encryptText(
      plainContent,
      pinOrPassword,
      salt,
      iv,
    );
    final note = SecretNoteModel(
      title: normalizedTitle,
      encryptedContent: encryptedContent,
      salt: salt,
      iv: iv,
      updatedAt: DateTime.now().toUtc(),
    );

    return (await _databaseHelper.database).insert(
      'secret_notes',
      note.toMap(),
    );
  }

  Future<List<SecretNoteModel>> getAllNotes({String? query}) async {
    final normalizedQuery = query?.trim();
    final rows = await (await _databaseHelper.database).query(
      'secret_notes',
      where: normalizedQuery == null || normalizedQuery.isEmpty
          ? null
          : 'title LIKE ?',
      whereArgs: normalizedQuery == null || normalizedQuery.isEmpty
          ? null
          : ['%$normalizedQuery%'],
      orderBy: 'updated_at DESC, id DESC',
    );
    return rows.map(SecretNoteModel.fromMap).toList(growable: false);
  }

  String? unlockNote(SecretNoteModel note, String pinOrPassword) {
    return _encryptionHelper.decryptText(
      note.encryptedContent,
      pinOrPassword,
      note.salt,
      note.iv,
    );
  }

  Future<SecretNoteModel> updateNoteContent(
    SecretNoteModel note,
    String newTitle,
    String newPlainContent,
    String pinOrPassword,
  ) async {
    final id = note.id;
    if (id == null) {
      throw ArgumentError.value(note.id, 'note.id', 'ID catatan tidak valid.');
    }
    final normalizedTitle = newTitle.trim();
    if (normalizedTitle.isEmpty) {
      throw ArgumentError.value(
        newTitle,
        'newTitle',
        'Judul catatan wajib diisi.',
      );
    }
    if (newPlainContent.trim().isEmpty) {
      throw ArgumentError.value(
        newPlainContent,
        'newPlainContent',
        'Isi rahasia wajib diisi.',
      );
    }
    if (pinOrPassword.isEmpty) {
      throw ArgumentError.value(
        pinOrPassword,
        'pinOrPassword',
        'PIN atau password wajib diisi.',
      );
    }

    final newIvBase64 = _encryptionHelper.generateRandomBase64(16);
    final newEncryptedBase64 = _encryptionHelper.encryptText(
      newPlainContent,
      pinOrPassword,
      note.salt,
      newIvBase64,
    );
    final updatedAt = DateTime.now().toUtc();
    final updatedNote = SecretNoteModel(
      id: id,
      title: normalizedTitle,
      encryptedContent: newEncryptedBase64,
      salt: note.salt,
      iv: newIvBase64,
      updatedAt: updatedAt,
    );

    final db = await _databaseHelper.database;
    final changedRows = await db.update(
      'secret_notes',
      {
        'title': normalizedTitle,
        'encrypted_content': newEncryptedBase64,
        'iv': newIvBase64,
        'updated_at': updatedAt.toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changedRows == 0) {
      throw StateError('Catatan tidak ditemukan.');
    }

    return updatedNote;
  }

  Future<void> deleteNote(int id) async {
    final deletedRows = await (await _databaseHelper.database).delete(
      'secret_notes',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (deletedRows == 0) {
      throw StateError('Catatan tidak ditemukan.');
    }
  }
}
