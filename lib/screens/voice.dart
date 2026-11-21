import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services.dart';
import '../store.dart';
import '../theme.dart';

class VoiceScreen extends StatefulWidget {
  const VoiceScreen({super.key});

  @override
  State<VoiceScreen> createState() => _VoiceScreenState();
}

class _VoiceScreenState extends State<VoiceScreen> {
  final _recorder = VoiceRecorder();
  final _player = VoicePlayer();

  @override
  void initState() {
    super.initState();
    _recorder.addListener(() {
      if (_recorder.micDenied && mounted) {
        _recorder.micDenied = false;
        showSnack(context, 'Permite el micrófono en los ajustes del teléfono para grabar notas de voz.');
      }
    });
  }

  @override
  void dispose() {
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _startRecording(AppStore store) async {
    await _player.stop();
    await _recorder.start(store.voiceDir);
  }

  Future<void> _finishRecording(AppStore store) async {
    final clip = await _recorder.stop();
    if (clip == null || !mounted) return;
    final note = store.addNote(clip.fileName, clip.duration);
    _askComment(store, note);
  }

  Future<void> _askComment(AppStore store, VoiceNote note) async {
    final text = await showDialog<String>(context: context, builder: (_) => const NoteCommentDialog());
    if (text != null && text.isNotEmpty) store.setNoteText(note.id, text);
  }

  Future<void> _confirmDelete(AppStore store, VoiceNote note) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Eliminar la nota de voz?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Eliminar', style: TextStyle(color: AppTheme.alert)),
          ),
        ],
      ),
    );
    if (ok == true) {
      if (_player.playingId == note.id) await _player.stop();
      store.deleteNote(note.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    return Scaffold(
      appBar: AppBar(title: Text('Notas de voz · ${store.data.patient.nickname}')),
      body: Column(
        children: [
          Expanded(
            child: ListenableBuilder(
              listenable: _player,
              builder: (context, _) => ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  if (store.data.notes.isEmpty)
                    const EmptyHint('Todavía no hay notas de voz. Mantén presionado el botón rojo para grabar.'),
                  for (final note in store.data.notes)
                    Padding(padding: const EdgeInsets.only(bottom: 10), child: _noteCard(store, note)),
                ],
              ),
            ),
          ),
          _recordBar(store),
        ],
      ),
    );
  }

  Widget _noteCard(AppStore store, VoiceNote note) {
    final playing = _player.playingId == note.id;
    return CardBox(
      onTap: () => _player.toggle(note, store.voiceDir),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(color: AppTheme.primary, shape: BoxShape.circle),
            child: Icon(playing ? Icons.stop : Icons.play_arrow, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${fmtDateTime(note.date)} · ${firstName(note.caregiverName)}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                if (note.text.isNotEmpty) Text(note.text, style: TextStyle(fontSize: 13, color: AppTheme.textSoft)),
              ],
            ),
          ),
          Pill(fmtDuration(note.duration)),
          IconButton(
            tooltip: 'Eliminar nota',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _confirmDelete(store, note),
          ),
        ],
      ),
    );
  }

  Widget _recordBar(AppStore store) {
    return Material(
      color: Colors.white,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: ListenableBuilder(
            listenable: _recorder,
            builder: (context, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onLongPressStart: (_) => _startRecording(store),
                  onLongPressEnd: (_) => _finishRecording(store),
                  onLongPressCancel: () => _finishRecording(store),
                  child: Semantics(
                    button: true,
                    label: 'Mantén presionado para grabar',
                    child: AnimatedScale(
                      scale: _recorder.isRecording ? 1.15 : 1,
                      duration: const Duration(milliseconds: 200),
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: const BoxDecoration(color: AppTheme.alert, shape: BoxShape.circle),
                        child: Icon(
                          _recorder.isRecording ? Icons.graphic_eq : Icons.mic,
                          color: Colors.white,
                          size: 34,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _recorder.isRecording
                      ? 'Grabando · ${fmtDuration(_recorder.elapsed)}'
                      : 'Mantén presionado para grabar',
                  style: TextStyle(fontSize: 13, color: AppTheme.textSoft),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Descripción opcional tras grabar una nota. El controlador vive con el diálogo:
/// si se liberara al cerrarlo, la animación de salida lo seguiría usando y la app fallaría.
class NoteCommentDialog extends StatefulWidget {
  const NoteCommentDialog({super.key});

  @override
  State<NoteCommentDialog> createState() => _NoteCommentDialogState();
}

class _NoteCommentDialogState extends State<NoteCommentDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nota guardada'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Descripción (opcional)'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Omitir')),
        TextButton(onPressed: () => Navigator.pop(context, _controller.text.trim()), child: const Text('Guardar')),
      ],
    );
  }
}
