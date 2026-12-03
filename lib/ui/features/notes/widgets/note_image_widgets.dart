import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/services/image_storage_service.dart';

/// Платформенный выбор картинок:
/// - На телефоне (Android/iOS): выбор источника «Из галереи» или «Камера».
/// - На Windows/ПК: системный диалог выбора одного или нескольких изображений.
class NoteImagePickerHelper {
  static final ImagePicker _mobilePicker = ImagePicker();

  static const XTypeGroup _imageTypeGroup = XTypeGroup(
    label: 'Изображения',
    extensions: ['png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp'],
  );

  static Future<List<String>> pickImages(
    BuildContext context, {
    required ImageStorageService imageStorage,
    required String? userId,
  }) async {
    if (Platform.isAndroid || Platform.isIOS) {
      return _pickOnMobile(
        context,
        imageStorage: imageStorage,
        userId: userId,
      );
    }
    return _pickOnDesktop(
      imageStorage: imageStorage,
      userId: userId,
    );
  }

  static Future<List<String>> _pickOnMobile(
    BuildContext context, {
    required ImageStorageService imageStorage,
    required String? userId,
  }) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Добавить картинку',
                    style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Из галереи'),
                subtitle: const Text('Выбрать изображение на телефоне'),
                onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
              ),
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Сделать фото (Камера)'),
                subtitle: const Text('Снять фотографию прямо сейчас'),
                onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
              ),
            ],
          ),
        ),
      ),
    );

    if (source == null) return const [];

    if (source == ImageSource.gallery) {
      final pickedFiles = await _mobilePicker.pickMultiImage(
        imageQuality: 90,
      );
      if (pickedFiles.isEmpty) return const [];
      final snippets = <String>[];
      for (final file in pickedFiles) {
        final bytes = await file.readAsBytes();
        final ext = file.name.contains('.') ? file.name.split('.').last : 'jpg';
        snippets.add(
          await imageStorage.saveImageBytes(
            bytes,
            extension: ext,
            userId: userId,
          ),
        );
      }
      return snippets;
    }

    final photo = await _mobilePicker.pickImage(
      source: ImageSource.camera,
      imageQuality: 90,
    );
    if (photo == null) return const [];
    final bytes = await photo.readAsBytes();
    final ext = photo.name.contains('.') ? photo.name.split('.').last : 'jpg';
    final snippet = await imageStorage.saveImageBytes(
      bytes,
      extension: ext,
      userId: userId,
    );
    return [snippet];
  }

  static Future<List<String>> _pickOnDesktop({
    required ImageStorageService imageStorage,
    required String? userId,
  }) async {
    final files = await openFiles(acceptedTypeGroups: const [_imageTypeGroup]);
    if (files.isEmpty) return const [];
    final snippets = <String>[];
    for (final file in files) {
      final bytes = await file.readAsBytes();
      final ext = file.name.contains('.') ? file.name.split('.').last : 'png';
      snippets.add(
        await imageStorage.saveImageBytes(
          bytes,
          extension: ext,
          userId: userId,
        ),
      );
    }
    return snippets;
  }
}

/// Загружает и отображает изображение заметки (из локального кэша или Supabase Storage)
/// с просмотром в полноэкранном зумируемом окне по нажатию.
class NoteImageTile extends StatefulWidget {
  const NoteImageTile({
    super.key,
    required this.fileName,
    required this.imageStorage,
    required this.userId,
    this.height,
    this.width,
    this.fit = BoxFit.cover,
    this.borderRadius = 12,
  });

  final String fileName;
  final ImageStorageService imageStorage;
  final String? userId;
  final double? height;
  final double? width;
  final BoxFit fit;
  final double borderRadius;

  @override
  State<NoteImageTile> createState() => _NoteImageTileState();
}

class _NoteImageTileState extends State<NoteImageTile> {
  late Future<File?> _fileFuture;

  @override
  void initState() {
    super.initState();
    _fileFuture = widget.imageStorage.resolveImageFile(
      widget.fileName,
      userId: widget.userId,
    );
  }

  @override
  void didUpdateWidget(covariant NoteImageTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fileName != widget.fileName ||
        oldWidget.userId != widget.userId) {
      _fileFuture = widget.imageStorage.resolveImageFile(
        widget.fileName,
        userId: widget.userId,
      );
    }
  }

  void _openLightbox(BuildContext context, File file) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black.withValues(alpha: 0.92),
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 5.0,
                child: Image.file(file, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 16,
              right: 16,
              child: IconButton.filled(
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return FutureBuilder<File?>(
      future: _fileFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            width: widget.width,
            height: widget.height ?? 120,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest
                  .withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(widget.borderRadius),
            ),
            child: const Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }

        final file = snapshot.data;
        if (file == null) {
          return Container(
            width: widget.width,
            height: widget.height ?? 96,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest
                  .withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(widget.borderRadius),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.broken_image_outlined,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 4),
                Text(
                  'Нет файла',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          );
        }

        return ClipRRect(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          child: InkWell(
            onTap: () => _openLightbox(context, file),
            child: Image.file(
              file,
              width: widget.width,
              height: widget.height,
              fit: widget.fit,
            ),
          ),
        );
      },
    );
  }
}

/// Горизонтальная лента прикреплённых картинок внутри редактора (видна сразу при редактировании).
class NoteImagesGalleryStrip extends StatelessWidget {
  const NoteImagesGalleryStrip({
    super.key,
    required this.imageFileNames,
    required this.imageStorage,
    required this.userId,
    required this.onRemoveImage,
  });

  final List<String> imageFileNames;
  final ImageStorageService imageStorage;
  final String? userId;
  final ValueChanged<String> onRemoveImage;

  @override
  Widget build(BuildContext context) {
    if (imageFileNames.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 104,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(24, 6, 24, 8),
        itemCount: imageFileNames.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final fileName = imageFileNames[index];
          return Stack(
            children: [
              NoteImageTile(
                fileName: fileName,
                imageStorage: imageStorage,
                userId: userId,
                width: 90,
                height: 90,
                borderRadius: 12,
              ),
              Positioned(
                top: 4,
                right: 4,
                child: Material(
                  color: Colors.black54,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => onRemoveImage(fileName),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(
                        Icons.close_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
