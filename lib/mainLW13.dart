import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory, File;
import 'dart:ui' show PointerDeviceKind;

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';


Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppStorage.init(); 
  runApp(const PhotoDiaryApp());
}

class PhotoDiaryApp extends StatelessWidget {
  const PhotoDiaryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AppStorage.darkMode,
      builder: (context, isDark, _) {
        return MaterialApp(
          title: 'Narxoz Photo Journal',
          debugShowCheckedModeBanner: false,
          scrollBehavior: AppScrollBehavior(),
          theme: buildAppTheme(Brightness.light),
          darkTheme: buildAppTheme(Brightness.dark),
          themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
          home: const DiaryScreen(),
        );
      },
    );
  }
}

class AppScrollBehavior extends MaterialScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
      };
}

class AppColors {
  final Color background;
  final Color surface;
  final Color primary;
  final Color accent;
  final Color muted;
  final Color border;

  const AppColors({
    required this.background,
    required this.surface,
    required this.primary,
    required this.accent,
    required this.muted,
    required this.border,
  });

  static const AppColors light = AppColors(
    background: Color(0xFFFAFAFA),
    surface: Colors.white,
    primary: Color(0xFF111111),
    accent: Color(0xFF0066CC),
    muted: Color(0xFF767676),
    border: Color(0xFFE5E5E5),
  );

  static const AppColors dark = AppColors(
    background: Color(0xFF0F0F10),
    surface: Color(0xFF1A1A1C),
    primary: Color(0xFFF2F2F2),
    accent: Color(0xFF4DA3FF),
    muted: Color(0xFF9A9AA0),
    border: Color(0xFF2E2E32),
  );

  static AppColors of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

ThemeData buildAppTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? AppColors.dark : AppColors.light;

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    scaffoldBackgroundColor: c.background,
    colorScheme: ColorScheme.fromSeed(
      seedColor: c.primary,
      brightness: brightness,
      primary: c.primary,
      onPrimary: c.surface,
      surface: c.surface,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.surface,
      foregroundColor: c.primary,
      elevation: 0,
      centerTitle: false,
      scrolledUnderElevation: 0.5,
      surfaceTintColor: Colors.transparent,
    ),
  );
}

class AppStorage {
  static const String keyDarkMode = 'app_theme_dark_mode';
  static const String keyDiary = 'diary_entries_json';

  static late final SharedPreferences prefs;
  static late final ValueNotifier<bool> darkMode;

  static Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    darkMode = ValueNotifier<bool>(prefs.getBool(keyDarkMode) ?? false);
  }

  static Future<void> setDarkMode(bool value) async {
    darkMode.value = value; // мгновенно меняем тему в UI
    await prefs.setBool(keyDarkMode, value);
  }

  static List<DiaryEntry> readDiary() {
    final raw = prefs.getString(keyDiary);
    if (raw == null || raw.isEmpty) return <DiaryEntry>[];

    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((item) => DiaryEntry.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return <DiaryEntry>[];
    }
  }

  static Future<void> saveDiary(List<DiaryEntry> entries) async {
    final encoded = jsonEncode(entries.map((e) => e.toJson()).toList());
    await prefs.setString(keyDiary, encoded);
  }
}

InputDecoration _inputDecoration(
  AppColors c, {
  required String hint,
  required IconData icon,
  Widget? suffix,
}) {
  OutlineInputBorder outline(Color color, double width) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: color, width: width),
      );

  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: c.muted, fontSize: 14),
    prefixIcon: Icon(icon, size: 20, color: c.muted),
    suffixIcon: suffix,
    filled: true,
    fillColor: c.surface,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: outline(c.border, 1),
    enabledBorder: outline(c.border, 1),
    disabledBorder: outline(c.border, 1),
    focusedBorder: outline(c.primary, 1.2),
  );
}

class DiaryEntry extends Equatable {
  final String id;
  final String photoPath;
  final String caption;
  final DateTime timestamp;
  final double? latitude;
  final double? longitude;
  final double? altitude;
  final double? accuracy;

  const DiaryEntry({
    required this.id,
    required this.photoPath,
    required this.caption,
    required this.timestamp,
    this.latitude,
    this.longitude,
    this.altitude,
    this.accuracy,
  });

  bool get hasLocation => latitude != null && longitude != null;

  Map<String, dynamic> toJson() => {
        'id': id,
        'photoPath': photoPath,
        'caption': caption,
        'timestamp': timestamp.toIso8601String(),
        'latitude': latitude,
        'longitude': longitude,
        'altitude': altitude,
        'accuracy': accuracy,
      };

  factory DiaryEntry.fromJson(Map<String, dynamic> json) {
    return DiaryEntry(
      id: json['id']?.toString() ?? '',
      photoPath: json['photoPath']?.toString() ?? '',
      caption: json['caption']?.toString() ?? '',
      timestamp: DateTime.tryParse(json['timestamp']?.toString() ?? '') ??
          DateTime.now(),
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      altitude: (json['altitude'] as num?)?.toDouble(),
      accuracy: (json['accuracy'] as num?)?.toDouble(),
    );
  }

  @override
  List<Object?> get props => [
        id,
        photoPath,
        caption,
        timestamp,
        latitude,
        longitude,
        altitude,
        accuracy,
      ];
}


String _formatDateTime(DateTime d) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} '
      '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
}

String _formatLatLng(double lat, double lng) {
  final ns = lat >= 0 ? 'N' : 'S';
  final ew = lng >= 0 ? 'E' : 'W';
  return '${lat.abs().toStringAsFixed(4)}° $ns, '
      '${lng.abs().toStringAsFixed(4)}° $ew';
}

Widget _photoImage(
  String path, {
  double? width,
  double? height,
  int? cacheWidth,
  required ImageErrorWidgetBuilder errorBuilder,
}) {
  if (kIsWeb) {
    return Image.network(
      path,
      width: width,
      height: height,
      fit: BoxFit.cover,
      cacheWidth: cacheWidth,
      errorBuilder: errorBuilder,
    );
  }

  return Image.file(
    File(path),
    width: width,
    height: height,
    fit: BoxFit.cover,
    cacheWidth: cacheWidth,
    errorBuilder: errorBuilder,
  );
}


class DiaryScreen extends StatefulWidget {
  const DiaryScreen({super.key});

  @override
  State<DiaryScreen> createState() => _DiaryScreenState();
}

class _DiaryScreenState extends State<DiaryScreen> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _captionController = TextEditingController();

  late final List<DiaryEntry> _entries;

  String? _photoPath;
  DateTime? _capturedAt;
  Position? _position;
  bool _isFetchingGps = false;

  @override
  void initState() {
    super.initState();
    _entries = AppStorage.readDiary();
  }

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }


  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(text), duration: const Duration(seconds: 3)),
      );
  }

  Future<void> _showActionDialog({
    required String title,
    required String message,
    required String actionLabel,
    required Future<void> Function() onAction,
  }) async {
    if (!mounted) return;
    final c = AppColors.of(context);

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: c.surface,
          title: Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: c.primary,
            ),
          ),
          content: Text(
            message,
            style: TextStyle(fontSize: 14, color: c.muted, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text('Болдырмау', style: TextStyle(color: c.muted)),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                onAction();
              },
              child: Text(actionLabel, style: TextStyle(color: c.accent)),
            ),
          ],
        );
      },
    );
  }

  Future<bool> _ensureMediaPermission(ImageSource source) async {
    if (kIsWeb) return true;

    final isCamera = source == ImageSource.camera;
    final permission = isCamera ? Permission.camera : Permission.photos;

    var status = await permission.status;
    if (status.isGranted || status.isLimited) return true;

    status = await permission.request();
    if (status.isGranted || status.isLimited) return true;

    if (!mounted) return false;

    if (status.isPermanentlyDenied || status.isRestricted) {
      await _showActionDialog(
        title: isCamera ? 'Камераға рұқсат жоқ' : 'Галереяға рұқсат жоқ',
        message: 'Рұқсат біржола бас тартылған. '
            'Оны қолданба параметрлерінен қосыңыз.',
        actionLabel: 'Параметрлер',
        onAction: () async {
          await openAppSettings();
        },
      );
    } else {
      _showMessage(
        isCamera ? 'Камераға рұқсат берілмеді' : 'Галереяға рұқсат берілмеді',
      );
    }
    return false;
  }

  Future<void> _pickImage(ImageSource source) async {
    if (!await _ensureMediaPermission(source)) return;

    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 1080,
      );
      if (picked == null) return;

      if (!mounted) return;
      setState(() {
        _photoPath = picked.path;
        _capturedAt = DateTime.now();
        _position = null; 
      });
      if (source == ImageSource.camera) {
        await _fetchGps();
      }
    } catch (_) {
      _showMessage('Фотоны алу мүмкін болмады');
    }
  }

  Future<void> _fetchGps() async {
    if (_isFetchingGps) return;
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      await _showActionDialog(
        title: 'GPS өшірулі',
        message: 'Орынды анықтау үшін құрылғыда геолокацияны (GPS) қосыңыз.',
        actionLabel: 'Параметрлер',
        onAction: () async {
          await Geolocator.openLocationSettings();
        },
      );
      return;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      _showMessage('Орынды анықтауға рұқсат берілмеді');
      return;
    }

    if (permission == LocationPermission.deniedForever) {
      await _showActionDialog(
        title: 'Геолокацияға рұқсат жоқ',
        message: 'Рұқсат біржола бас тартылған. '
            'Оны қолданба параметрлерінен қосыңыз.',
        actionLabel: 'Параметрлер',
        onAction: () async {
          await Geolocator.openAppSettings();
        },
      );
      return;
    }
    if (!mounted) return;
    setState(() => _isFetchingGps = true);

    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      ).timeout(const Duration(seconds: 20));

      if (!mounted) return;
      setState(() => _position = position);
    } on TimeoutException {
      _showMessage('GPS сигналы табылмады (Timeout). Ашық жерде қайталаңыз.');
    } catch (_) {
      _showMessage('Орынды анықтау мүмкін болмады');
    } finally {
      if (mounted) setState(() => _isFetchingGps = false);
    }
  }

  Future<String> _persistPhoto(String sourcePath) async {
    if (kIsWeb) {
      try {
        final bytes = await XFile(sourcePath).readAsBytes();
        return 'data:image/jpeg;base64,${base64Encode(bytes)}';
      } catch (_) {
        return sourcePath;
      }
    }

    try {
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory('${docs.path}/diary_photos');
      if (!await dir.exists()) await dir.create(recursive: true);

      final dot = sourcePath.lastIndexOf('.');
      final ext = dot == -1 ? '.jpg' : sourcePath.substring(dot);
      final target =
          '${dir.path}/${DateTime.now().microsecondsSinceEpoch}$ext';

      await File(sourcePath).copy(target);
      return target;
    } catch (_) {
      return sourcePath;
    }
  }

  Future<void> _saveEntry() async {
    FocusScope.of(context).unfocus();

    final photoPath = _photoPath;
    if (photoPath == null) {
      _showMessage('Алдымен фото түсіріңіз немесе галереядан таңдаңыз');
      return;
    }

    final storedPath = await _persistPhoto(photoPath);
    final caption = _captionController.text.trim();
    final p = _position;

    final entry = DiaryEntry(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      photoPath: storedPath,
      caption: caption.isEmpty ? 'Тақырыпсыз' : caption,
      timestamp: _capturedAt ?? DateTime.now(),
      latitude: p?.latitude,
      longitude: p?.longitude,
      altitude: p?.altitude,
      accuracy: p?.accuracy,
    );

    if (!mounted) return;
    setState(() {
      _entries.insert(0, entry);
      _photoPath = null;
      _capturedAt = null;
      _position = null;
    });
    _captionController.clear();

    await AppStorage.saveDiary(_entries);
    _showMessage('Жазба күнделікке сақталды');
  }

  Future<void> _deleteEntry(DiaryEntry entry) async {
    setState(() => _entries.removeWhere((e) => e.id == entry.id));
    await AppStorage.saveDiary(_entries);

    if (kIsWeb) return;

    try {
      final file = File(entry.photoPath);
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Narxoz Photo Journal',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 18,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Қараңғы режим (Dark Mode)',
            icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              size: 22,
            ),
            onPressed: () => AppStorage.setDarkMode(!isDark),
          ),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: c.border, height: 1),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              keyboardDismissBehavior:
                  ScrollViewKeyboardDismissBehavior.onDrag,
              itemCount: _entries.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) return _buildComposer(c);

                final entry = _entries[index - 1];
                return _DiaryTile(
                  key: ValueKey(entry.id),
                  entry: entry,
                  onDelete: () => _deleteEntry(entry),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildComposer(AppColors c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildPreview(c),
        const SizedBox(height: 12),
        _buildInfoCard(c),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _filledButton(
                c,
                icon: Icons.photo_camera_rounded,
                label: 'Камера',
                onPressed: () => _pickImage(ImageSource.camera),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _filledButton(
                c,
                icon: Icons.photo_library_rounded,
                label: 'Галерея',
                onPressed: () => _pickImage(ImageSource.gallery),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 48,
          child: _isFetchingGps
              ? Center(
                  child: CircularProgressIndicator(
                    color: c.primary,
                    strokeWidth: 2.5,
                  ),
                )
              : OutlinedButton.icon(
                  onPressed: _fetchGps,
                  icon: const Icon(Icons.my_location_rounded, size: 18),
                  label: const Text('GPS алу (Fetch GPS)'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: c.primary,
                    side: BorderSide(color: c.border),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _captionController,
          textInputAction: TextInputAction.done,
          cursorColor: c.primary,
          style: TextStyle(fontSize: 14, color: c.primary),
          decoration: _inputDecoration(
            c,
            hint: 'Сурет тақырыбы (Caption)',
            icon: Icons.edit_outlined,
          ),
        ),
        const SizedBox(height: 10),
        _filledButton(
          c,
          icon: Icons.save_rounded,
          label: 'Күнделікке сақтау (Save Entry)',
          onPressed: _saveEntry,
        ),
        const SizedBox(height: 24),
        Text(
          'Күнделік жазбалары (${_entries.length})',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: c.primary,
          ),
        ),
        const SizedBox(height: 12),
        if (_entries.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: Text(
                'Әзірге жазбалар жоқ. Алғашқы фотоңызды түсіріңіз.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: c.muted),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPreview(AppColors c) {
    final path = _photoPath;

    return Container(
      height: 240,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: path == null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.photo_camera_outlined,
                        size: 48, color: c.muted),
                    const SizedBox(height: 8),
                    Text(
                      'Фото таңдалмаған',
                      style: TextStyle(fontSize: 13, color: c.muted),
                    ),
                  ],
                ),
              )
            : _photoImage(
                path,
                width: double.infinity,
                height: double.infinity,
                errorBuilder: (_, __, ___) => Center(
                  child: Icon(Icons.broken_image, size: 40, color: c.muted),
                ),
              ),
      ),
    );
  }

  Widget _buildInfoCard(AppColors c) {
    final p = _position;
    final t = _capturedAt;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border),
      ),
      child: Column(
        children: [
          _InfoRow(
            icon: Icons.place_outlined,
            label: 'Latitude',
            value: p == null ? '—' : p.latitude.toStringAsFixed(6),
          ),
          _InfoRow(
            icon: Icons.explore_outlined,
            label: 'Longitude',
            value: p == null ? '—' : p.longitude.toStringAsFixed(6),
          ),
          _InfoRow(
            icon: Icons.terrain_outlined,
            label: 'Altitude',
            value: p == null ? '—' : '${p.altitude.toStringAsFixed(1)} m',
          ),
          _InfoRow(
            icon: Icons.gps_fixed_rounded,
            label: 'Accuracy',
            value: p == null ? '—' : '± ${p.accuracy.toStringAsFixed(1)} m',
          ),
          _InfoRow(
            icon: Icons.schedule_rounded,
            label: 'Timestamp',
            value: t == null ? '—' : _formatDateTime(t),
          ),
        ],
      ),
    );
  }

  Widget _filledButton(
    AppColors c, {
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      height: 48,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.surface,
          elevation: 0,
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: c.muted),
          const SizedBox(width: 8),
          Text(label, style: TextStyle(fontSize: 13, color: c.muted)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: c.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DiaryTile extends StatelessWidget {
  final DiaryEntry entry;
  final VoidCallback onDelete;

  const _DiaryTile({super.key, required this.entry, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: _photoImage(
              entry.photoPath,
              width: 72,
              height: 72,
              cacheWidth: 216, // миниатюра не держит в памяти полный кадр
              errorBuilder: (_, __, ___) => Container(
                width: 72,
                height: 72,
                color: c.background,
                child: Icon(Icons.broken_image, color: c.muted),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.caption,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: c.primary,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.place_outlined, size: 14, color: c.muted),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        entry.hasLocation
                            ? _formatLatLng(entry.latitude!, entry.longitude!)
                            : 'GPS деректері жоқ',
                        style: TextStyle(fontSize: 12, color: c.muted),
                      ),
                    ),
                  ],
                ),
                if (entry.accuracy != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    '± ${entry.accuracy!.toStringAsFixed(1)} m',
                    style: TextStyle(fontSize: 11, color: c.muted),
                  ),
                ],
                const SizedBox(height: 2),
                Text(
                  _formatDateTime(entry.timestamp),
                  style: TextStyle(fontSize: 11, color: c.muted),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Жою',
            icon: Icon(Icons.delete_outline_rounded, color: c.muted, size: 22),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}