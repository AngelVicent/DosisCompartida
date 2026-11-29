import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:record/record.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:uuid/uuid.dart';

import 'models.dart';

// ---------- Notificaciones locales ----------

class Notifications {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static Future<void> init() async {
    try {
      tz.initializeTimeZones();
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
      _ready = true;
    } catch (e) {
      debugPrint('No se pudieron iniciar las notificaciones: $e');
    }
  }

  static Future<void> requestPermission() async {
    if (!_ready) return;
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      await _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(
        alert: true,
        sound: true,
      );
    } catch (e) {
      debugPrint('Permiso de notificaciones: $e');
    }
  }

  /// Programa un recordatorio semanal por horario (a la hora y, opcionalmente, 15 min antes).
  static Future<void> reschedule(AppData data) async {
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
      if (!data.settings.pushEnabled) return;

      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'dosis',
          'Recordatorios de medicinas',
          channelDescription: 'Avisos de la hora de cada dosis',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      );

      for (final med in data.medications) {
        if (!med.isActive) continue; // tratamiento suspendido o terminado
        // Si el médico cambió un horario pero hoy aún rige el anterior, se avisa una última vez.
        for (final s in med.pastSchedules) {
          final now = DateTime.now();
          final at = s.timeOn(now);
          if (at == null || !s.covers(at)) continue;
          for (final offset in s.remindBefore ? [0, 15] : [0]) {
            final when = at.subtract(Duration(minutes: offset));
            if (!when.isAfter(now)) continue;
            await _plugin.zonedSchedule(
              id: _id('${s.id}-hoy-$offset'),
              title: offset == 0 ? 'Hora de la medicina' : 'Medicina en 15 minutos',
              body: '${data.patient.nickname}: ${med.fullName} a las ${fmtMinutes(s.minutes)}',
              scheduledDate: tz.TZDateTime.from(when, tz.local),
              notificationDetails: details,
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            );
          }
        }
        for (final s in med.schedules) {
          for (final weekday in s.weekdays) {
            final offsets = s.remindBefore ? [0, 15] : [0];
            for (final offset in offsets) {
              var minutes = s.minutes - offset;
              var wd = weekday;
              if (minutes < 0) {
                minutes += 1440;
                wd = wd == 1 ? 7 : wd - 1;
              }
              await _plugin.zonedSchedule(
                id: _id('${s.id}-$weekday-$offset'),
                title: offset == 0 ? 'Hora de la medicina' : 'Medicina en 15 minutos',
                body: '${data.patient.nickname}: ${med.fullName} a las ${fmtMinutes(s.minutes)}',
                scheduledDate: _next(wd, minutes),
                notificationDetails: details,
                androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
                matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
              );
            }
          }
        }
      }
    } catch (e) {
      debugPrint('No se pudieron programar los recordatorios: $e');
    }
  }

  /// Muestra una notificación inmediata (por ejemplo, una reposición por autorizar).
  static Future<void> showNow(String title, String body) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        id: DateTime.now().millisecondsSinceEpoch & 0x7fffffff,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'reposicion',
            'Reposiciones',
            channelDescription: 'Avisos de reposición de medicamentos',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
    } catch (e) {
      debugPrint('No se pudo mostrar la notificación: $e');
    }
  }

  static int _id(String key) => key.hashCode & 0x7fffffff;

  static tz.TZDateTime _next(int weekday, int minutes) {
    final now = tz.TZDateTime.now(tz.local);
    var d = tz.TZDateTime(tz.local, now.year, now.month, now.day, minutes ~/ 60, minutes % 60);
    while (d.weekday != weekday || !d.isAfter(now)) {
      d = d.add(const Duration(days: 1));
    }
    return d;
  }
}

// ---------- Grabación de voz ----------

class RecordedClip {
  RecordedClip(this.fileName, this.duration);
  final String fileName;
  final Duration duration;
}

class VoiceRecorder extends ChangeNotifier {
  final AudioRecorder _rec = AudioRecorder();
  final Stopwatch _watch = Stopwatch();
  Timer? _timer;
  String? _fileName;
  String? _dir;
  bool _wants = false;

  bool isRecording = false;
  bool micDenied = false;
  Duration elapsed = Duration.zero;

  Future<void> start(String dir) async {
    _wants = true;
    try {
      if (!await _rec.hasPermission()) {
        micDenied = true;
        _wants = false;
        notifyListeners();
        return;
      }
      if (!_wants || isRecording) return;
      final name = '${const Uuid().v4()}.m4a';
      await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: '$dir/$name');
      if (!_wants) {
        // El usuario soltó antes de que empezara la grabación.
        await _rec.stop();
        _delete(dir, name);
        return;
      }
      _dir = dir;
      _fileName = name;
      _watch
        ..reset()
        ..start();
      elapsed = Duration.zero;
      isRecording = true;
      _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        elapsed = _watch.elapsed;
        notifyListeners();
      });
      notifyListeners();
    } catch (e) {
      debugPrint('Error al grabar: $e');
      _wants = false;
    }
  }

  /// Detiene la grabación. Devuelve null si no había nada o duró menos de un segundo.
  Future<RecordedClip?> stop() async {
    _wants = false;
    _timer?.cancel();
    _timer = null;
    if (!isRecording) return null;
    final name = _fileName!;
    final dir = _dir!;
    final duration = _watch.elapsed;
    _watch.stop();
    isRecording = false;
    try {
      await _rec.stop();
    } catch (_) {}
    notifyListeners();
    if (duration < const Duration(seconds: 1)) {
      _delete(dir, name);
      return null;
    }
    return RecordedClip(name, duration);
  }

  void _delete(String dir, String name) {
    try {
      File('$dir/$name').deleteSync();
    } catch (_) {}
  }

  @override
  void dispose() {
    _timer?.cancel();
    _rec.dispose();
    super.dispose();
  }
}

// ---------- Reproducción de voz ----------

class VoicePlayer extends ChangeNotifier {
  VoicePlayer() {
    _player.onPlayerComplete.listen((_) {
      playingId = null;
      notifyListeners();
    });
  }

  final AudioPlayer _player = AudioPlayer();
  String? playingId;

  Future<void> toggle(VoiceNote note, String dir) async {
    if (playingId == note.id) {
      await stop();
      return;
    }
    await _player.stop();
    try {
      await _player.play(DeviceFileSource('$dir/${note.fileName}'));
      playingId = note.id;
    } catch (e) {
      debugPrint('No se pudo reproducir: $e');
      playingId = null;
    }
    notifyListeners();
  }

  Future<void> stop() async {
    await _player.stop();
    playingId = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }
}
