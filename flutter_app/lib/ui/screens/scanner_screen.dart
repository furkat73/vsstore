import "package:flutter/material.dart";
import "package:mobile_scanner/mobile_scanner.dart";
import "package:url_launcher/url_launcher.dart";

import "../../domain/barcode.dart";
import "../../domain/models.dart";
import "../../domain/pricing.dart";
import "../../services/barcode_lookup_service.dart";
import "../theme.dart";
import "../widgets.dart";
import "operation_screens.dart";
import "product_detail_screen.dart";
import "product_form_screen.dart";

enum ScannerMode { global, receipt, shipment }

/// Сканер штрихкодов: камера (ML Kit), ручной ввод и привязка кодов.
///
/// В режиме `pickMode` экран возвращает выбранный код через Navigator.pop.
class ScannerPage extends StatefulWidget {
  const ScannerPage({
    super.key,
    this.pickMode = false,
    this.mode = ScannerMode.global,
    this.operationId,
  });

  final bool pickMode;
  final ScannerMode mode;
  final String? operationId;

  @override
  State<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<ScannerPage> {
  final MobileScannerController controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
      BarcodeFormat.code128,
    ],
  );
  final TextEditingController manual = TextEditingController();

  Product? product;
  bool notFound = false;
  String code = "";
  String? error;
  OnlineProductInfo? onlineInfo;
  List<OnlineProductInfo> onlineCandidates = [];
  bool onlineSearching = false;
  double qty = 1;
  int added = 0;
  bool cameraOn = false;
  bool busy = false;
  bool paused = false;
  bool loadedSession = false;
  OperationWithLines? session;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!loadedSession && widget.operationId != null) {
      loadedSession = true;
      _loadSession();
    }
  }

  @override
  void dispose() {
    manual.dispose();
    controller.dispose();
    super.dispose();
  }

  Future<void> _loadSession() async {
    final id = widget.operationId;
    if (id == null) return;
    final store = StoreScope.of(context);
    final loaded = await store.loadOperation(id);
    if (!mounted) return;
    setState(() => session = loaded);
  }

  String get _modeLabel => switch (widget.mode) {
    ScannerMode.receipt => "Приход · ${session?.operation.number ?? ""}",
    ScannerMode.shipment => "Отгрузка · ${session?.operation.number ?? ""}",
    ScannerMode.global => "Поиск товара в локальной базе",
  };

  void _reset() {
    setState(() {
      product = null;
      notFound = false;
      code = "";
      error = null;
      onlineInfo = null;
      onlineCandidates = [];
      onlineSearching = false;
      qty = 1;
      paused = false;
    });
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (paused || capture.barcodes.isEmpty) return;
    // В кадре может быть несколько кодов (или первый без значения) — берём первый непустой.
    String? raw;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value != null && value.isNotEmpty) {
        raw = value;
        break;
      }
    }
    if (raw == null) return;
    paused = true;
    if (widget.pickMode) {
      setState(() {
        code = normalizeBarcode(raw);
        cameraOn = false;
      });
      return;
    }
    await _lookup(raw);
  }

  Future<void> _lookup(String rawCode) async {
    final value = rawCode.trim();
    if (value.isEmpty) return;
    final store = StoreScope.of(context);
    setState(() {
      error = null;
      code = value;
      busy = true;
      onlineInfo = null;
      onlineCandidates = [];
      onlineSearching = false;
    });
    final found = await store.findProductForScan(value);
    if (!mounted) return;
    if (found != null) {
      setState(() {
        busy = false;
        product = found;
        notFound = false;
        paused = true;
      });
      return;
    }

    // В локальной базе товара нет — ищем данные для автозаполнения карточки.
    setState(() {
      busy = false;
      product = null;
      notFound = true;
      error = "Штрихкод $value не найден";
      // Не найден — можно сразу сканировать следующий товар.
      paused = false;
      onlineSearching = !widget.pickMode;
    });
    if (widget.pickMode) return;

    final candidates = await const BarcodeLookupService().lookupCandidates(
      value,
    );
    if (!mounted || code != value) return;
    setState(() {
      onlineSearching = false;
      onlineCandidates = candidates;
    });
  }

  Future<void> _openProductForm(OnlineProductInfo? info) async {
    final current = code;
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ProductFormScreen(initialBarcode: current, prefill: info),
      ),
    );
    if (!mounted) return;
    // Карточка сохранена — сразу ищем этот код, чтобы показать товар.
    if (created == true && current.isNotEmpty) await _lookup(current);
  }

  Future<void> _confirm() async {
    final current = product;
    if (current == null) return;
    final store = StoreScope.of(context);
    final id = widget.operationId;
    setState(() => busy = true);
    try {
      if (widget.mode == ScannerMode.receipt && id != null) {
        await store.addToReceipt(id, current.id, qty: qty);
        setState(() => added += qty.round());
      } else if (widget.mode == ScannerMode.shipment && id != null) {
        for (var index = 0; index < qty.round(); index += 1) {
          final ok = await store.verifyShipmentScan(
            id,
            current.barcode.isEmpty ? current.id : current.barcode,
          );
          if (!ok) break;
        }
        setState(() => added += qty.round());
      }
      await _loadSession();
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (mounted) _reset();
  }

  Future<void> _receiptFromProduct() async {
    final current = product;
    if (current == null) return;
    final store = StoreScope.of(context);
    setState(() => busy = true);
    final receipt = await store.createReceiptDraft();
    if (receipt != null) {
      await store.addToReceipt(receipt.operation.id, current.id, qty: qty);
    }
    if (!mounted) return;
    setState(() => busy = false);
    if (receipt == null) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => OperationScreen(operationId: receipt.operation.id),
      ),
    );
  }

  Future<void> _bindToProduct() async {
    final picked = await pickProduct(
      context,
      title: "Привязать штрихкод к товару",
    );
    if (picked == null || !mounted) return;
    final store = StoreScope.of(context);
    await store.bindBarcode(picked.id, code);
    if (!mounted) return;
    await _lookup(code);
  }

  Future<void> _createProduct() => _openProductForm(onlineInfo);

  Future<void> _selectOnlineCandidate(OnlineProductInfo info) async {
    setState(() => onlineInfo = info);
    if (widget.mode == ScannerMode.global) await _openProductForm(info);
  }

  @override
  Widget build(BuildContext context) {
    const dark = Color(0xFF171515);

    return Scaffold(
      backgroundColor: dark,
      appBar: AppBar(
        backgroundColor: dark,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Сканирование",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            Text(
              _modeLabel,
              style: const TextStyle(fontSize: 11, color: Colors.white54),
            ),
          ],
        ),
        actions: [
          if (added > 0)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white12,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    "+$added",
                    style: const TextStyle(fontSize: 11, color: Colors.white),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          _cameraPanel(),
          const SizedBox(height: 12),
          if (error != null) _errorCard(error!),
          if (product != null) ...[
            _productCard(product!),
            const SizedBox(height: 10),
            _qtyRow(),
            const SizedBox(height: 10),
            _actions(),
          ] else if (notFound) ...[
            _notFoundCard(),
          ],
          if (product == null) ...[
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: manual,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: "Штрихкод или SKU",
                      hintStyle: const TextStyle(color: Colors.white38),
                      fillColor: Colors.white10,
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Colors.white24),
                      ),
                    ),
                    onSubmitted: _lookup,
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 52),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    backgroundColor: Colors.white12,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => _lookup(manual.text),
                  child: const Text("Найти"),
                ),
              ],
            ),
          ],
          if (widget.pickMode) ...[
            const SizedBox(height: 14),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.ink,
              ),
              onPressed: code.isEmpty
                  ? null
                  : () => Navigator.pop(context, normalizeBarcode(code)),
              child: const Text("Применить код"),
            ),
            if (code.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  formatBarcode(code),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: "monospace",
                    fontSize: 13,
                    color: Colors.white70,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
          ],
          if (widget.mode != ScannerMode.global && session != null) ...[
            const SizedBox(height: 14),
            _sessionCard(session!),
          ],
        ],
      ),
    );
  }

  Widget _cameraPanel() {
    return Container(
      height: 280,
      decoration: BoxDecoration(
        color: const Color(0xFF241F1D),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Colors.white12),
      ),
      clipBehavior: Clip.antiAlias,
      child: cameraOn
          ? Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(
                  controller: controller,
                  onDetect: _onDetect,
                  fit: BoxFit.cover,
                  errorBuilder: (context, exception) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        "Камера недоступна: $exception",
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ),
                Center(
                  child: Container(
                    width: 220,
                    height: 150,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white70, width: 2),
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: IconButton(
                    tooltip: "Фонарик",
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black38,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () async {
                      try {
                        await controller.toggleTorch();
                      } catch (_) {}
                    },
                    icon: const Icon(Icons.flashlight_on_outlined, size: 20),
                  ),
                ),
              ],
            )
          : Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.qr_code_scanner,
                    size: 46,
                    color: Colors.white24,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    "Камера выключена",
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppColors.ink,
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                    ),
                    onPressed: () => setState(() => cameraOn = true),
                    icon: const Icon(Icons.photo_camera_outlined, size: 18),
                    label: const Text("Сканировать камерой"),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _errorCard(String text) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF3A2225),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF7A3B47)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, size: 16, color: Color(0xFFE29AA8)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 11,
                color: Color(0xFFF0C6CE),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _productCard(Product item) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.check_circle, size: 15, color: AppColors.green),
              const SizedBox(width: 6),
              const Text(
                "Товар найден в базе",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.green,
                ),
              ),
              const Spacer(),
              Text(
                formatBarcode(item.barcode),
                style: const TextStyle(fontSize: 10, color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            item.name,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          if (item.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                item.description,
                style: const TextStyle(fontSize: 11, color: AppColors.muted),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _mini(
                  label: "Себестоимость",
                  value: formatMoney(item.unitCost),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _mini(
                  label: "Цена продажи",
                  value: formatMoney(item.salePrice),
                  color: AppColors.accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _mini(label: "Вес", value: formatWeight(item.weightKg)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _mini(
                  label: "Остаток",
                  value:
                      "${formatQty(item.stockQty)} · свободно ${formatQty(item.availableQty)}",
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _mini({required String label, required String value, Color? color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFBF7F4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 9, color: AppColors.muted),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color ?? AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }

  Widget _qtyRow() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white10,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Text(
            "Количество",
            style: TextStyle(fontSize: 12, color: Colors.white70),
          ),
          const Spacer(),
          IconButton(
            onPressed: () => setState(() => qty = qty > 1 ? qty - 1 : 1),
            icon: const Icon(Icons.remove, size: 18, color: Colors.white),
          ),
          Text(
            formatQty(qty),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          IconButton(
            onPressed: () => setState(() => qty += 1),
            icon: const Icon(Icons.add, size: 18, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _actions() {
    if (widget.mode != ScannerMode.global) {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white24),
              ),
              onPressed: busy ? null : _reset,
              child: const Text("Ещё товар"),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: busy ? null : _confirm,
              child: Text(
                widget.mode == ScannerMode.receipt
                    ? "Добавить в приход"
                    : "Подтвердить отгрузку",
              ),
            ),
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white24),
            ),
            onPressed: busy ? null : _reset,
            child: const Text("Ещё"),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white24),
            ),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ProductDetailScreen(productId: product!.id),
              ),
            ),
            child: const Text("Карточка"),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: busy ? null : _receiptFromProduct,
            child: const Text("В приход"),
          ),
        ),
      ],
    );
  }

  Future<void> _retryOnlineLookup() async {
    final value = code;
    if (value.isEmpty) return;
    setState(() {
      onlineSearching = true;
      onlineInfo = null;
      onlineCandidates = [];
    });
    final candidates = await const BarcodeLookupService().lookupCandidates(
      value,
    );
    if (!mounted || code != value) return;
    setState(() {
      onlineSearching = false;
      onlineCandidates = candidates;
    });
  }

  Future<void> _openBrowserSearch() async {
    final opened = await launchUrl(
      BarcodeLookupService.browserSearchUri(code),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Не удалось открыть браузер")),
      );
    }
  }

  Widget _notFoundCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.error_outline, size: 15, color: Color(0xFFC07D38)),
              SizedBox(width: 6),
              Text(
                "Штрихкод не найден в базе",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFC07D38),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            formatBarcode(code),
            style: const TextStyle(
              fontFamily: "monospace",
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 10),
          if (onlineSearching) _onlineSearchingBlock(),
          if (!onlineSearching && onlineCandidates.isNotEmpty)
            _onlineResultsBlock(onlineCandidates),
          if (!onlineSearching && onlineCandidates.isEmpty && !widget.pickMode)
            _onlineEmptyBlock(),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    foregroundColor: AppColors.ink,
                  ),
                  onPressed: busy ? null : _bindToProduct,
                  child: const Text("Привязать"),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                  ),
                  onPressed: busy ? null : _createProduct,
                  child: Text(
                    onlineInfo == null
                        ? "Создать товар"
                        : "Создать выбранный вариант",
                  ),
                ),
              ),
            ],
          ),
          if (!onlineSearching && !widget.pickMode)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Center(
                child: TextButton.icon(
                  onPressed: busy ? null : _retryOnlineLookup,
                  icon: const Icon(Icons.travel_explore, size: 16),
                  label: const Text("Искать в интернете ещё раз"),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _onlineSearchingBlock() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F7FF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: const [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              "Ищем информацию о товаре по штрихкоду…",
              style: TextStyle(fontSize: 11, color: AppColors.ink, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _onlineResultsBlock(List<OnlineProductInfo> candidates) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFEDF8F1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Найдено вариантов: ${candidates.length}. Выберите нужный товар:",
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.green,
            ),
          ),
          const SizedBox(height: 8),
          ...candidates.map((candidate) {
            final selected = identical(onlineInfo, candidate);
            return Card(
              margin: const EdgeInsets.only(bottom: 6),
              color: Colors.white,
              child: ListTile(
                dense: true,
                title: Text(
                  candidate.name,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  [
                    if (candidate.brand.isNotEmpty) candidate.brand,
                    if (candidate.description.isNotEmpty) candidate.description,
                    candidate.source,
                  ].join(" · "),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10),
                ),
                trailing: Icon(
                  selected ? Icons.check_circle : Icons.chevron_right,
                  color: selected ? AppColors.green : AppColors.muted,
                ),
                onTap: () => _selectOnlineCandidate(candidate),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _onlineEmptyBlock() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "В каталогах товар не найден. Попробуйте найти штрихкод в каталоге "
          "Victoria’s Secret.",
          style: TextStyle(fontSize: 11, color: AppColors.muted, height: 1.4),
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _openBrowserSearch,
            icon: const Icon(Icons.open_in_browser, size: 16),
            label: const Text("Открыть результаты поиска"),
          ),
        ),
      ],
    );
  }

  Widget _sessionCard(OperationWithLines data) {
    final lines = data.lines;
    final progress = widget.mode == ScannerMode.shipment
        ? lines.fold<double>(0, (sum, line) => sum + line.pickedQty)
        : lines.fold<double>(0, (sum, line) => sum + line.qty);
    final total = data.operation.totalQty;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white10,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                widget.mode == ScannerMode.shipment ? "Проверено" : "В приходе",
                style: const TextStyle(fontSize: 11, color: Colors.white54),
              ),
              const Spacer(),
              Text(
                "${formatQty(progress)} / ${formatQty(total)}",
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (lines.isEmpty)
            const Text(
              "Пока пусто — отсканируйте товар",
              style: TextStyle(fontSize: 11, color: Colors.white38),
            ),
          ...lines
              .take(6)
              .map(
                (line) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          line.productName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                      Text(
                        widget.mode == ScannerMode.shipment
                            ? "${formatQty(line.pickedQty)}/${formatQty(line.qty)}"
                            : formatQty(line.qty),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          if (lines.length > 6)
            Text(
              "и ещё ${lines.length - 6}…",
              style: const TextStyle(fontSize: 10, color: Colors.white38),
            ),
        ],
      ),
    );
  }
}
