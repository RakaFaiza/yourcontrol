import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_colors.dart';
import '../models/note_model.dart';
import '../services/note_service.dart';

class NotesScreen extends StatefulWidget {
  const NotesScreen({this.noteService, super.key});

  final NoteService? noteService;

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  late final NoteService _noteService;
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  late Future<List<SecretNoteModel>> _notes;

  @override
  void initState() {
    super.initState();
    _noteService = widget.noteService ?? NoteService();
    _loadNotes();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _loadNotes() {
    _notes = _noteService.getAllNotes(query: _query);
  }

  void _onSearchChanged(String value) {
    setState(() {
      _query = value;
      _loadNotes();
    });
  }

  Future<void> _refreshNotes() async {
    setState(_loadNotes);
    await _notes;
  }

  Future<void> _createNote() async {
    final noteInput = await showModalBottomSheet<_NewNoteInput>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => const _CreateNoteSheet(),
    );
    if (noteInput == null || !mounted) return;

    try {
      await _noteService.createNote(
        noteInput.title,
        noteInput.content,
        noteInput.password,
      );
      if (!mounted) return;
      await _refreshNotes();
      if (mounted) _showMessage('Catatan rahasia berhasil disimpan.');
    } catch (error) {
      if (mounted) _showMessage('Catatan gagal disimpan: $error');
    }
  }

  Future<void> _unlockNote(SecretNoteModel note) async {
    final password = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) =>
          _UnlockNoteDialog(note: note, noteService: _noteService),
    );
    if (password == null || !mounted) return;

    final plainText = _noteService.unlockNote(note, password);
    if (plainText == null) {
      _showMessage('PIN atau Password salah!');
      return;
    }

    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => _NoteEditorScreen(
          note: note,
          plainContent: plainText,
          password: password,
          noteService: _noteService,
        ),
      ),
    );
    if (!mounted) return;
    await _refreshNotes();
    final remainingNotes = await _noteService.getAllNotes(query: _query);
    if (mounted && !remainingNotes.any((item) => item.id == note.id)) {
      _showMessage('Catatan rahasia telah dimusnahkan');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Catatan Rahasia',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Cari judul catatan...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Hapus pencarian',
                          onPressed: () {
                            _searchController.clear();
                            _onSearchChanged('');
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                  filled: true,
                  fillColor: AppColors.softWhite,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: AppColors.electricBlue,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<SecretNoteModel>>(
                future: _notes,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: CircularProgressIndicator(
                        color: AppColors.electricBlue,
                      ),
                    );
                  }
                  if (snapshot.hasError) {
                    return _NotesMessage(
                      icon: Icons.error_outline_rounded,
                      title: 'Catatan gagal dimuat',
                      detail: '${snapshot.error}',
                      onRetry: _refreshNotes,
                    );
                  }

                  final notes = snapshot.data ?? const <SecretNoteModel>[];
                  if (notes.isEmpty) {
                    return _NotesMessage(
                      icon: Icons.lock_outline_rounded,
                      title: _query.isEmpty
                          ? 'Brankas catatan masih kosong'
                          : 'Catatan tidak ditemukan',
                      detail: _query.isEmpty
                          ? 'Buat catatan terenkripsi pertama Anda.'
                          : 'Coba kata kunci judul yang lain.',
                    );
                  }

                  return RefreshIndicator(
                    color: AppColors.electricBlue,
                    onRefresh: _refreshNotes,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
                      itemCount: notes.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 10),
                      itemBuilder: (context, index) => _NoteCard(
                        note: notes[index],
                        onTap: () => _unlockNote(notes[index]),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Buat catatan',
        onPressed: _createNote,
        shape: const CircleBorder(),
        backgroundColor: AppColors.electricBlue,
        foregroundColor: Colors.white,
        child: Container(
          width: 56,
          height: 56,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            gradient: AppColors.primaryGradient,
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.note_add_rounded, size: 25),
        ),
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({required this.note, required this.onTap});

  final SecretNoteModel note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
            boxShadow: [
              BoxShadow(
                color: AppColors.electricBlue.withValues(alpha: 0.05),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.lock_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      note.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'Diperbarui ${DateFormat('d MMM yyyy, HH:mm').format(note.updatedAt.toLocal())}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Terkunci • Ketuk untuk membuka',
                      style: TextStyle(
                        color: AppColors.electricBlue,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NewNoteInput {
  const _NewNoteInput({
    required this.title,
    required this.content,
    required this.password,
  });

  final String title;
  final String content;
  final String password;
}

class _CreateNoteSheet extends StatefulWidget {
  const _CreateNoteSheet();

  @override
  State<_CreateNoteSheet> createState() => _CreateNoteSheetState();
}

class _CreateNoteSheetState extends State<_CreateNoteSheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmationController = TextEditingController();
  bool _hidePassword = true;
  bool _hideConfirmation = true;

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.clear();
    _contentController.dispose();
    _passwordController.clear();
    _passwordController.dispose();
    _confirmationController.clear();
    _confirmationController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(
      _NewNoteInput(
        title: _titleController.text.trim(),
        content: _contentController.text,
        password: _passwordController.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _SheetFrame(
      title: 'Buat Catatan Rahasia',
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _titleController,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: _noteInputDecoration(
                label: 'Judul Catatan',
                hint: 'Contoh: Ide pribadi',
                icon: Icons.title_rounded,
              ),
              validator: _requiredValidator('Judul catatan wajib diisi.'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _contentController,
              textCapitalization: TextCapitalization.sentences,
              minLines: 4,
              maxLines: 7,
              decoration: _noteInputDecoration(
                label: 'Isi Rahasia',
                hint: 'Tulis isi catatan rahasia...',
                icon: Icons.notes_rounded,
              ),
              validator: _requiredValidator('Isi rahasia wajib diisi.'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _passwordController,
              obscureText: _hidePassword,
              decoration:
                  _noteInputDecoration(
                    label: 'PIN / Password Khusus File Ini',
                    hint: 'Buat PIN atau password',
                    icon: Icons.key_rounded,
                  ).copyWith(
                    suffixIcon: IconButton(
                      tooltip: _hidePassword
                          ? 'Lihat password'
                          : 'Sembunyikan password',
                      onPressed: () =>
                          setState(() => _hidePassword = !_hidePassword),
                      icon: Icon(
                        _hidePassword
                            ? Icons.visibility_rounded
                            : Icons.visibility_off_rounded,
                      ),
                    ),
                  ),
              validator: _requiredValidator('PIN atau password wajib diisi.'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _confirmationController,
              obscureText: _hideConfirmation,
              decoration:
                  _noteInputDecoration(
                    label: 'Konfirmasi PIN / Password',
                    hint: 'Ketik ulang PIN atau password',
                    icon: Icons.verified_user_outlined,
                  ).copyWith(
                    suffixIcon: IconButton(
                      tooltip: _hideConfirmation
                          ? 'Lihat konfirmasi'
                          : 'Sembunyikan konfirmasi',
                      onPressed: () => setState(
                        () => _hideConfirmation = !_hideConfirmation,
                      ),
                      icon: Icon(
                        _hideConfirmation
                            ? Icons.visibility_rounded
                            : Icons.visibility_off_rounded,
                      ),
                    ),
                  ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Konfirmasi PIN atau password wajib diisi.';
                }
                if (value != _passwordController.text) {
                  return 'PIN atau password tidak sama.';
                }
                return null;
              },
            ),
            const SizedBox(height: 20),
            _NoteSubmitButton(label: 'Enkripsi & Simpan', onPressed: _submit),
          ],
        ),
      ),
    );
  }
}

String? Function(String?) _requiredValidator(String message) {
  return (value) => value == null || value.trim().isEmpty ? message : null;
}

class _UnlockNoteDialog extends StatefulWidget {
  const _UnlockNoteDialog({required this.note, required this.noteService});

  final SecretNoteModel note;
  final NoteService noteService;

  @override
  State<_UnlockNoteDialog> createState() => _UnlockNoteDialogState();
}

class _UnlockNoteDialogState extends State<_UnlockNoteDialog> {
  final _passwordController = TextEditingController();
  bool _obscureText = true;
  String? _errorMessage;

  @override
  void dispose() {
    _passwordController.clear();
    _passwordController.dispose();
    super.dispose();
  }

  void _unlock() {
    final password = _passwordController.text;
    if (password.isEmpty) {
      setState(() => _errorMessage = 'PIN atau Password wajib diisi.');
      return;
    }
    if (widget.noteService.unlockNote(widget.note, password) == null) {
      setState(() => _errorMessage = 'PIN atau Password salah!');
      return;
    }
    Navigator.of(context).pop(password);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Buka Catatan'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Masukkan PIN / Password untuk "${widget.note.title}".'),
          const SizedBox(height: 14),
          TextField(
            controller: _passwordController,
            autofocus: true,
            obscureText: _obscureText,
            onSubmitted: (_) => _unlock(),
            decoration: InputDecoration(
              labelText: 'PIN / Password File',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              suffixIcon: IconButton(
                tooltip: _obscureText ? 'Lihat teks' : 'Sembunyikan teks',
                onPressed: () => setState(() => _obscureText = !_obscureText),
                icon: Icon(
                  _obscureText
                      ? Icons.visibility_rounded
                      : Icons.visibility_off_rounded,
                ),
              ),
            ),
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: 10),
            Text(
              _errorMessage!,
              style: const TextStyle(
                color: Colors.red,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _unlock,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.electricBlue,
          ),
          child: const Text('Buka'),
        ),
      ],
    );
  }
}

class _NoteEditorScreen extends StatefulWidget {
  const _NoteEditorScreen({
    required this.note,
    required this.plainContent,
    required this.password,
    required this.noteService,
  });

  final SecretNoteModel note;
  final String plainContent;
  final String password;
  final NoteService noteService;

  @override
  State<_NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<_NoteEditorScreen> {
  late final TextEditingController _titleController;
  late final TextEditingController _contentController;
  late SecretNoteModel _note;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _note = widget.note;
    _titleController = TextEditingController(text: widget.note.title);
    _contentController = TextEditingController(text: widget.plainContent);
  }

  @override
  void dispose() {
    _titleController.clear();
    _titleController.dispose();
    _contentController.clear();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _saveChanges() async {
    if (_titleController.text.trim().isEmpty ||
        _contentController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Judul dan isi catatan wajib diisi.')),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final updatedNote = await widget.noteService.updateNoteContent(
        _note,
        _titleController.text,
        _contentController.text,
        widget.password,
      );
      if (!mounted) return;
      setState(() {
        _note = updatedNote;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Perubahan berhasil dienkripsi dan disimpan.'),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Perubahan gagal disimpan: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _deleteNote() async {
    final firstConfirmation = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Peringatan Sistem (1/3): Hapus Catatan?'),
        content: const Text(
          'Catatan terenkripsi ini akan dihapus dari brankas lokal.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Lanjutkan (1/3)'),
          ),
        ],
      ),
    );
    if (firstConfirmation != true || !mounted) return;

    final secondConfirmation = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(
          Icons.warning_amber_rounded,
          color: Colors.red,
          size: 38,
        ),
        title: const Text('Peringatan Sistem (2/3): Tidak Dapat Dipulihkan'),
        content: const Text(
          'Data yang sudah dihapus tidak memiliki recycle bin dan tidak bisa '
          'dikembalikan oleh sistem maupun Eka.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Saya Paham (2/3)'),
          ),
        ],
      ),
    );
    if (secondConfirmation != true || !mounted) return;

    final finalAuthorization = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _FinalDeleteAuthorizationDialog(
        note: _note,
        noteService: widget.noteService,
      ),
    );
    if (finalAuthorization != true || !mounted) return;

    try {
      final id = _note.id;
      if (id == null) throw StateError('ID catatan tidak valid.');
      await widget.noteService.deleteNote(id);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Catatan gagal dihapus: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(true),
        ),
        title: const Text('Catatan Terbuka'),
        actions: [
          IconButton(
            tooltip: 'Kunci catatan',
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.lock_outline_rounded),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: const Row(
                children: [
                  Icon(Icons.lock_open_rounded, color: AppColors.electricBlue),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Catatan terbuka sementara di perangkat ini.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _titleController,
              textCapitalization: TextCapitalization.sentences,
              decoration: _noteInputDecoration(
                label: 'Judul Catatan',
                hint: 'Judul',
                icon: Icons.title_rounded,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _contentController,
              textCapitalization: TextCapitalization.sentences,
              minLines: 10,
              maxLines: null,
              decoration: _noteInputDecoration(
                label: 'Isi Rahasia',
                hint: 'Isi catatan',
                icon: Icons.notes_rounded,
              ).copyWith(alignLabelWithHint: true),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _isSaving ? null : _saveChanges,
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.lock_reset_rounded),
                label: const Text('Simpan Perubahan'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.electricBlue,
                  minimumSize: const Size.fromHeight(50),
                ),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _isSaving ? null : _deleteNote,
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Hapus Catatan'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.redAccent,
                side: const BorderSide(color: Color(0xFFFFCDD2)),
                minimumSize: const Size.fromHeight(48),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                onPressed: () => Navigator.of(context).pop(true),
                icon: const Icon(Icons.lock_rounded, size: 18),
                label: const Text('Kunci & Keluar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FinalDeleteAuthorizationDialog extends StatefulWidget {
  const _FinalDeleteAuthorizationDialog({
    required this.note,
    required this.noteService,
  });

  final SecretNoteModel note;
  final NoteService noteService;

  @override
  State<_FinalDeleteAuthorizationDialog> createState() =>
      _FinalDeleteAuthorizationDialogState();
}

class _FinalDeleteAuthorizationDialogState
    extends State<_FinalDeleteAuthorizationDialog> {
  final _passwordController = TextEditingController();
  bool _obscureText = true;
  String? _errorMessage;

  @override
  void dispose() {
    _passwordController.clear();
    _passwordController.dispose();
    super.dispose();
  }

  void _authorize() {
    final password = _passwordController.text;
    if (password.isEmpty) {
      setState(() => _errorMessage = 'PIN atau Password wajib diisi.');
      return;
    }
    if (widget.noteService.unlockNote(widget.note, password) == null) {
      setState(() => _errorMessage = 'PIN atau Password salah!');
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: const Icon(Icons.key_rounded, color: AppColors.electricBlue),
      title: const Text('Peringatan Sistem (3/3): Otorisasi Akhir'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Ketik ulang PIN / Password catatan ini untuk mengotorisasi '
            'pemusnahan permanen.',
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _passwordController,
            autofocus: true,
            obscureText: _obscureText,
            onSubmitted: (_) => _authorize(),
            decoration: InputDecoration(
              labelText: 'PIN / Password File',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              suffixIcon: IconButton(
                tooltip: _obscureText ? 'Lihat teks' : 'Sembunyikan teks',
                onPressed: () => setState(() => _obscureText = !_obscureText),
                icon: Icon(
                  _obscureText
                      ? Icons.visibility_rounded
                      : Icons.visibility_off_rounded,
                ),
              ),
            ),
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: 10),
            Text(
              _errorMessage!,
              style: const TextStyle(
                color: Colors.red,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _authorize,
          style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
          child: const Text('Otorisasi Hapus'),
        ),
      ],
    );
  }
}

class _NotesMessage extends StatelessWidget {
  const _NotesMessage({
    required this.icon,
    required this.title,
    this.detail,
    this.onRetry,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final Future<void> Function()? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: const BoxDecoration(
                gradient: AppColors.primaryGradient,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 34, color: Colors.white),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (detail != null) ...[
              const SizedBox(height: 7),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ],
            if (onRetry != null) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Coba lagi'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SheetHandle(),
          const SizedBox(height: 20),
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 18),
          child,
        ],
      ),
    );
  }
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 42,
        height: 4,
        decoration: BoxDecoration(
          color: AppColors.border,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    );
  }
}

class _NoteSubmitButton extends StatelessWidget {
  const _NoteSubmitButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.electricBlue,
          minimumSize: const Size.fromHeight(50),
        ),
        child: Text(label),
      ),
    );
  }
}

InputDecoration _noteInputDecoration({
  required String label,
  required String hint,
  required IconData icon,
}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    prefixIcon: Icon(icon, color: AppColors.textSecondary),
    filled: true,
    fillColor: AppColors.softWhite,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AppColors.electricBlue, width: 1.5),
    ),
  );
}
