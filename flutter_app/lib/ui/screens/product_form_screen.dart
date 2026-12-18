import "package:flutter/material.dart";
import "package:url_launcher/url_launcher.dart";

import "../../domain/barcode.dart";
import "../../domain/models.dart";
import "../../domain/pricing.dart";
import "../../services/barcode_lookup_service.dart";
import "../../services/inventory_service.dart";
import "../product_image.dart";
import "../theme.dart";
import "../widgets.dart";
import "products_screen.dart";
import "scanner_screen.dart";

class ProductFormScreen extends StatefulWidget {
  const ProductFormScreen({
    super.key,
    this.product,
    this.initialBarcode = "",
    this.prefill,
  });

  final Product? product;
  final String initialBarcode;

  /// Данные, найденные по штрихкоду: ими сразу заполняется новая карточка.
  final OnlineProductInfo? prefill;

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  late final TextEditingController name = TextEditingController(
    text: widget.product?.name ?? widget.prefill?.name ?? "",
  );
  late final TextEditingController sku = TextEditingController(
    text: widget.product?.sku ?? "",
  );
  late final TextEditingController barcode = TextEditingController(
    text: widget.product?.barcode ?? widget.initialBarcode,
  );
  late final TextEditingController description = TextEditingController(
    text: widget.product?.description ?? widget.prefill?.description ?? "",
  );
  late final TextEditingController sourcePrice = TextEditingController(
    text: widget.product == null ? "" : _plain(widget.product!.sourcePrice),
  );
  late final TextEditingController weightKg = TextEditingController(
    text: widget.product == null ? "" : _plain(widget.product!.weightKg),
  );
  late final TextEditingController stock = TextEditingController(
    text: widget.product == null ? "0" : _plain(widget.product!.stockQty),
  );

  late Category category =
      widget.product?.category ?? widget.prefill?.category ?? Category.perfume;
  late String imagePath = widget.product?.imagePath ?? "";
  bool saving = false;
  bool lookingUp = false;
  bool lookupFailed = false;
  String? lookupNote;

  @override
  void initState() {
    super.initState();
    for (final controller in [sourcePrice, weightKg]) {
      controller.addListener(() => setState(() {}));
    }
    if (widget.product == null && widget.prefill?.imageUrl.isNotEmpty == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _downloadPrefillImage(widget.prefill!.imageUrl);
      });
    }
  }

  @override
  void dispose() {
    for (final controller in [
      name,
      sku,
      barcode,
      description,
      sourcePrice,
      weightKg,
      stock,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  static String _plain(num value) =>
      value % 1 == 0 ? value.toInt().toString() : value.toString();

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final settings = store.settings;
    final preview = priceProduct(
      sourcePrice: toNumber(sourcePrice.text),
      fxRateToUzs: settings.fxRateToUzs,
      weightKg: toNumber(weightKg.text),
      logisticsRatePerKg: settings.logisticsRatePerKg,
      markupMultiplier: settings.markupMultiplier,
      extraCostPerUnit: settings.extraCostPerUnit,
      roundStepUzs: settings.roundStepUzs,
    );
    final isEdit = widget.product != null;

    return Scaffold(
      appBar: AppBar(title: Text(isEdit ? "Товар" : "Новый товар")),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
        children: [
          if (widget.prefill != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.accentSoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.auto_awesome,
                    size: 16,
                    color: AppColors.accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "Данные заполнены автоматически по штрихкоду (${widget.prefill!.source}). "
                      "Проверьте название, цену закупки и вес.",
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.ink,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          _label("Фото товара"),
          ProductImageEditor(imagePath: imagePath, onTap: _pickImage),
          const SizedBox(height: 16),
          _label("Наименование"),
          TextField(
            controller: name,
            decoration: const InputDecoration(
              hintText: "Например, Bare Vanilla",
            ),
          ),
          const SizedBox(height: 14),
          _label("Категория"),
          CategorySelect(
            value: category,
            onChanged: (value) => setState(() => category = value),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label("SKU"),
                    TextField(
                      controller: sku,
                      decoration: const InputDecoration(hintText: "VS-PRF-001"),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label("Штрихкод"),
                    TextField(
                      controller: barcode,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        hintText: "EAN-13",
                        suffixIcon: IconButton(
                          tooltip: "Сканировать",
                          icon: const Icon(Icons.qr_code_scanner, size: 20),
                          onPressed: _scanBarcode,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: lookingUp || saving
                  ? null
                  : () => _fillFromBarcode(barcode.text),
              icon: lookingUp
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.travel_explore, size: 16),
              label: Text(
                lookingUp
                    ? "Ищем данные по штрихкоду…"
                    : "Заполнить данные по штрихкоду",
              ),
            ),
          ),
          if (lookupNote != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                lookupNote!,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.muted,
                  height: 1.4,
                ),
              ),
            ),
          if (lookupFailed)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _openBrowserSearch,
                icon: const Icon(Icons.open_in_browser, size: 16),
                label: const Text("Открыть поиск по штрихкоду"),
              ),
            ),
          const SizedBox(height: 8),
          _label("Описание"),
          TextField(
            controller: description,
            maxLines: 2,
            decoration: const InputDecoration(
              hintText: "Объём, аромат, размер",
            ),
          ),
          const SizedBox(height: 18),
          const Divider(),
          const SizedBox(height: 14),
          _label("Цена закупки, USD"),
          TextField(
            controller: sourcePrice,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(hintText: "24"),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label("Вес, кг"),
                    TextField(
                      controller: weightKg,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(hintText: "0.45"),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label(isEdit ? "Остаток" : "Начальный остаток"),
                    TextField(
                      controller: stock,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(hintText: "0"),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SectionCard(
            color: AppColors.accentSoft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Расчёт цены",
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(height: 8),
                KeyValueRow(
                  label: "Товар",
                  value: formatMoney(preview.goodsCostUzs),
                ),
                KeyValueRow(
                  label: "Логистика (${formatWeight(toNumber(weightKg.text))})",
                  value: formatMoney(preview.logisticsCostUzs),
                ),
                KeyValueRow(
                  label: "Себестоимость",
                  value: formatMoney(preview.unitCost),
                  strong: true,
                ),
                KeyValueRow(
                  label:
                      "Наценка ×${preview.markupMultiplier.toStringAsFixed(preview.markupMultiplier % 1 == 0 ? 0 : 1)}",
                  value: "маржа ${formatCompact(preview.marginUzs)}",
                ),
                const Divider(height: 20),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        "Цена продажи",
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      formatMoney(preview.salePrice),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.accent,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            "Курс ${formatMoney(store.settings.fxRateToUzs)} · логистика "
            "${formatMoney(store.settings.logisticsRatePerKg)}/кг · шаг ${formatMoney(store.settings.roundStepUzs)}",
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: FilledButton(
            onPressed: saving ? null : _save,
            child: Text(
              saving
                  ? "Сохраняем…"
                  : (isEdit ? "Сохранить изменения" : "Добавить товар"),
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: AppColors.muted,
      ),
    ),
  );

  Future<void> _pickImage() async {
    final store = StoreScope.of(context);
    final picked = await pickProductImage(
      context,
      service: store.imageService,
      currentPath: imagePath,
    );
    if (picked == null || !mounted) return;
    setState(() => imagePath = picked.remove ? "" : picked.path);
  }

  Future<void> _scanBarcode() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const ScannerPage(pickMode: true)),
    );
    if (code != null && code.isNotEmpty) {
      final value = normalizeBarcode(code);
      setState(() => barcode.text = value);
      // Сразу подтягиваем название, описание и категорию по отсканированному коду.
      await _fillFromBarcode(value);
    }
  }

  Future<void> _fillFromBarcode(String rawCode) async {
    final value = normalizeBarcode(rawCode);
    if (value.isEmpty) {
      setState(() => lookupNote = "Сначала укажите или отсканируйте штрихкод");
      return;
    }
    setState(() {
      barcode.text = value;
      lookingUp = true;
      lookupFailed = false;
      lookupNote = null;
    });
    final candidates = await const BarcodeLookupService().lookupCandidates(
      value,
    );
    if (!mounted) return;
    if (candidates.isEmpty) {
      setState(() {
        lookingUp = false;
        lookupFailed = true;
        lookupNote =
            "По коду ${formatBarcode(value)} данные не найдены — заполните поля вручную";
      });
      return;
    }

    final info = candidates.length == 1
        ? candidates.single
        : await _chooseOnlineCandidate(candidates);
    if (!mounted) return;
    if (info == null) {
      setState(() => lookingUp = false);
      return;
    }

    var downloadedImage = false;
    if (info.imageUrl.isNotEmpty && imagePath.trim().isEmpty) {
      final store = StoreScope.of(context);
      try {
        final path = await store.imageService.downloadFromUrl(info.imageUrl);
        if (!mounted) return;
        imagePath = path;
        downloadedImage = true;
      } catch (_) {
        // Фото необязательно: поля товара всё равно можно сохранить.
      }
    }
    if (!mounted) return;
    setState(() {
      lookingUp = false;
      // Заполняем только пустые поля, чтобы не затереть введённое вручную.
      var filled = downloadedImage;
      if (name.text.trim().isEmpty) {
        name.text = info.name;
        filled = true;
      }
      if (description.text.trim().isEmpty && info.description.isNotEmpty) {
        description.text = info.description;
        filled = true;
      }
      if (widget.product == null) {
        category = info.category;
        filled = true;
      }
      lookupNote = filled
          ? "Данные заполнены автоматически (${info.source}).${downloadedImage ? " Фото загружено." : ""} Проверьте цену закупки и вес."
          : "Данные по коду найдены, но поля уже заполнены — ничего не изменено";
    });
  }

  Future<OnlineProductInfo?> _chooseOnlineCandidate(
    List<OnlineProductInfo> candidates,
  ) {
    return showDialog<OnlineProductInfo>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Выберите найденный товар"),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: candidates.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final candidate = candidates[index];
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(candidate.name),
                subtitle: Text(
                  [
                    if (candidate.brand.isNotEmpty) candidate.brand,
                    if (candidate.description.isNotEmpty) candidate.description,
                    candidate.source,
                  ].join(" · "),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => Navigator.pop(context, candidate),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Отмена"),
          ),
        ],
      ),
    );
  }

  Future<void> _openBrowserSearch() async {
    final value = normalizeBarcode(barcode.text);
    if (value.isEmpty) return;
    final opened = await launchUrl(
      BarcodeLookupService.browserSearchUri(value),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Не удалось открыть браузер")),
      );
    }
  }

  Future<void> _downloadPrefillImage(String rawUrl) async {
    if (rawUrl.trim().isEmpty || imagePath.trim().isNotEmpty || !mounted) {
      return;
    }
    final store = StoreScope.of(context);
    try {
      final path = await store.imageService.downloadFromUrl(rawUrl);
      if (!mounted || imagePath.trim().isNotEmpty) return;
      setState(() => imagePath = path);
    } catch (_) {
      // Пользователь всё равно может добавить фото из галереи или камеры.
    }
  }

  Future<void> _save() async {
    final store = StoreScope.of(context);
    setState(() => saving = true);
    final input = ProductInput(
      name: name.text,
      category: category,
      sku: sku.text,
      barcode: barcode.text,
      description: description.text,
      imagePath: imagePath,
      sourcePrice: toNumber(sourcePrice.text),
      weightKg: toNumber(weightKg.text),
      stockQty: toNumber(stock.text),
    );

    final result = widget.product == null
        ? await store.createProduct(input)
        : await store.updateProduct(widget.product!, input);
    if (!mounted) return;
    setState(() => saving = false);
    if (result != null && mounted) Navigator.pop(context, true);
  }
}
