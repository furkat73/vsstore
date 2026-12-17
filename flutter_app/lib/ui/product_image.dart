import "dart:io";

import "package:file_picker/file_picker.dart";
import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:image_picker/image_picker.dart";

import "../services/product_image_service.dart";
import "theme.dart";

/// Результат выбора фото товара.
class ProductImagePicked {
  /// Выбрано новое изображение (путь к сохранённому файлу в папке приложения).
  const ProductImagePicked.path(this.path) : remove = false;

  /// Пользователь попросил убрать фото.
  const ProductImagePicked.remove() : path = "", remove = true;

  final String path;
  final bool remove;
}

/// Фото товара из локального файла с аккуратной заглушкой, если файла нет.
class ProductImageView extends StatelessWidget {
  const ProductImageView({
    super.key,
    required this.path,
    this.width = double.infinity,
    this.height = 200,
    this.borderRadius = 14,
    this.fit = BoxFit.cover,
    this.emptyHint = "Нет фото",
  });

  final String path;
  final double width;
  final double height;
  final double borderRadius;
  final BoxFit fit;
  final String emptyHint;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final value = path.trim();
    if (value.isEmpty) {
      return ClipRRect(borderRadius: radius, child: _placeholder(emptyHint));
    }
    final compact = height <= 60 || width <= 60;
    return ClipRRect(
      borderRadius: radius,
      child: Image.file(
        File(value),
        width: width,
        height: height,
        fit: fit,
        // Декодируем уменьшенную копию, чтобы большие фото с камеры не съедали память.
        cacheWidth: compact ? 200 : 1200,
        errorBuilder: (context, error, stackTrace) => _placeholder("Фото не найдено"),
      ),
    );
  }

  Widget _placeholder(String hint) {
    final compact = height <= 60 || width <= 60;
    return Container(
      width: width,
      height: height,
      color: AppColors.accentSoft,
      alignment: Alignment.center,
      padding: EdgeInsets.all(compact ? 0 : 12),
      child: compact
          ? const Icon(Icons.image_outlined, size: 20, color: AppColors.accent)
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.add_a_photo_outlined, size: 28, color: AppColors.accent),
                const SizedBox(height: 8),
                Text(
                  hint,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, color: AppColors.muted, height: 1.35),
                ),
              ],
            ),
    );
  }
}

/// Превью фото товара в карточке и форме: нажатие открывает выбор источника.
class ProductImageEditor extends StatelessWidget {
  const ProductImageEditor({
    super.key,
    required this.imagePath,
    required this.onTap,
    this.height = 190,
  });

  final String imagePath;
  final VoidCallback onTap;
  final double height;

  @override
  Widget build(BuildContext context) {
    final hasImage = imagePath.trim().isNotEmpty;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          children: [
            ProductImageView(
              path: imagePath,
              height: hasImage ? height : 130,
              borderRadius: 16,
              emptyHint: "Фото ещё не добавлено",
            ),
            Positioned(
              right: 10,
              bottom: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.64),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      hasImage ? Icons.edit_outlined : Icons.add_a_photo_outlined,
                      size: 14,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      hasImage ? "Изменить фото" : "Добавить фото",
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Нижняя панель выбора источника фото: сайт, файл/галерея или камера.
Future<ProductImagePicked?> pickProductImage(
  BuildContext context, {
  required ProductImageService service,
  String currentPath = "",
}) {
  return showModalBottomSheet<ProductImagePicked>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _ProductImageSheet(service: service, currentPath: currentPath),
  );
}

class _ProductImageSheet extends StatefulWidget {
  const _ProductImageSheet({required this.service, required this.currentPath});

  final ProductImageService service;
  final String currentPath;

  @override
  State<_ProductImageSheet> createState() => _ProductImageSheetState();
}

class _ProductImageSheetState extends State<_ProductImageSheet> {
  bool busy = false;
  String busyLabel = "";
  String? error;

  String _cleanError(Object error) {
    if (error is PlatformException) {
      return switch (error.code) {
        "camera_access_denied" => "Нет доступа к камере. Разрешите его в настройках приложения.",
        "photo_access_denied" => "Нет доступа к файлам. Разрешите его в настройках приложения.",
        "no_available_camera" => "На устройстве не найдена камера.",
        _ => (error.message?.trim().isNotEmpty ?? false)
            ? error.message!.trim()
            : "Не удалось получить фото",
      };
    }
    var text = error.toString();
    if (text.startsWith("Exception: ")) text = text.substring(11);
    return text;
  }

  Future<void> _pickFromUrl() async {
    final controller = TextEditingController();
    final url = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Фото с сайта"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Вставьте ссылку на страницу товара или прямую ссылку на картинку — "
              "фото загрузится и сохранится в приложении.",
              style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.url,
              autocorrect: false,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(hintText: "https://…"),
              onSubmitted: (value) => Navigator.pop(dialogContext, value),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text("Отмена")),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(110, 44)),
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text("Загрузить"),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (url == null || url.trim().isEmpty) return;
    setState(() {
      busy = true;
      busyLabel = "Загружаем изображение с сайта…";
      error = null;
    });
    try {
      final path = await widget.service.downloadFromUrl(url);
      if (!mounted) return;
      Navigator.pop(context, ProductImagePicked.path(path));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = _cleanError(e);
      });
    }
  }

  Future<void> _pickFromFile() async {
    setState(() => error = null);
    try {
      final file = await FilePicker.pickFile(type: FileType.image, dialogTitle: "Фото товара");
      if (file == null || !mounted) return;
      setState(() {
        busy = true;
        busyLabel = "Сохраняем изображение…";
      });
      final bytes = await file.readAsBytes();
      final path = await widget.service.saveBytes(bytes);
      if (!mounted) return;
      Navigator.pop(context, ProductImagePicked.path(path));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = _cleanError(e);
      });
    }
  }

  Future<void> _pickFromCamera() async {
    setState(() => error = null);
    try {
      final shot = await ImagePicker().pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.rear,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 88,
      );
      if (shot == null || !mounted) return;
      setState(() {
        busy = true;
        busyLabel = "Сохраняем фото…";
      });
      final bytes = await shot.readAsBytes();
      final path = await widget.service.saveBytes(bytes);
      if (!mounted) return;
      Navigator.pop(context, ProductImagePicked.path(path));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = _cleanError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasImage = widget.currentPath.trim().isNotEmpty;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4)),
            ),
            const SizedBox(height: 14),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text("Фото товара", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 4),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                "Откуда добавить изображение?",
                style: TextStyle(fontSize: 13, color: AppColors.muted),
              ),
            ),
            const SizedBox(height: 14),
            if (busy)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 34),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 14),
                    Text(busyLabel, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                  ],
                ),
              )
            else ...[
              if (error != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.accentSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.error_outline, size: 18, color: AppColors.accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          error!,
                          style: const TextStyle(fontSize: 12, color: AppColors.ink, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Card(
                child: Column(
                  children: [
                    _option(
                      icon: Icons.language,
                      title: "Из сайта",
                      subtitle: "Ссылка на страницу товара или картинку",
                      onTap: _pickFromUrl,
                    ),
                    const Divider(height: 1, indent: 16, endIndent: 16),
                    _option(
                      icon: Icons.photo_library_outlined,
                      title: "Из файла или галереи",
                      subtitle: "Выбрать изображение на телефоне",
                      onTap: _pickFromFile,
                    ),
                    const Divider(height: 1, indent: 16, endIndent: 16),
                    _option(
                      icon: Icons.photo_camera_outlined,
                      title: "С камеры",
                      subtitle: "Сфотографировать товар",
                      onTap: _pickFromCamera,
                    ),
                    if (hasImage) ...[
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      _option(
                        icon: Icons.delete_outline,
                        title: "Убрать фото",
                        subtitle: "Удалить изображение из карточки",
                        color: AppColors.accent,
                        onTap: () => Navigator.pop(context, const ProductImagePicked.remove()),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("Отмена"),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _option({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Color? color,
  }) {
    return ListTile(
      leading: Icon(icon, size: 22, color: color ?? AppColors.ink),
      title: Text(
        title,
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: color ?? AppColors.ink),
      ),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
      trailing: Icon(Icons.chevron_right, size: 18, color: color ?? AppColors.muted),
      onTap: onTap,
    );
  }
}
